#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "theme.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

// A hyprctl whose reload reports the new Super + Y binding from then on. A file
// named failure beside it makes the configuration report an error.
QString savingHyprctl(const QString &directory) {
    const QString command = fakeHyprctl(directory);
    write(command, "#!/bin/bash\n"
                   "cd \"$(dirname \"$0\")\"\n"
                   "case \"$1\" in\n"
                   "  -j)\n"
                   "    if [[ -f loaded ]]; then\n"
                   "      echo '[{\"key\":\"Y\",\"modmask\":64,\"description\":\"Test\"}]'\n"
                   "    else\n"
                   "      echo '[{\"keycode\":10,\"modmask\":64,\"description\":\"Workspace\"}]'\n"
                   "    fi ;;\n"
                   "  reload) touch loaded; echo ok ;;\n"
                   "  configerrors) if [[ -f failure ]]; then echo \"Error\"; fi ;;\n"
                   "esac\n"
                   "exit 0\n");
    return command;
}

QByteArray read(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QStringList backups(const QString &directory) {
    return QDir(directory).entryList({"bindings.lua.bak.*"}, QDir::Files);
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

class MsShortcutsTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }


    void saveAndRollback() {
        QTemporaryDir dir;
        const QString file = dir.path() + "/ms-shortcuts.lua";
        QVERIFY(write(file, "-- Test\n"));
        const QByteArray bindings = "dofile(\"ms-shortcuts.lua\")\n";
        QVERIFY(write(dir.path() + "/bindings.lua", bindings));
        const auto tool = savingHyprctl(dir.path());
        Backend backend(dir.path(), tool);
        QTRY_VERIFY(!backend.busy());
        backend.capture(Qt::Key_1, Qt::MetaModifier, 10);
        QCOMPARE(backend.conflict(), QString("Workspace"));
        backend.capture(Qt::Key_Y, Qt::MetaModifier, 29);
        QVERIFY(write(dir.path() + "/failure", "1"));
        backend.save("echo hello", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString("Error"));
        QCOMPARE(lines(file), 1);
        QVERIFY(QFile::remove(dir.path() + "/failure"));
        backend.save("echo \"hello\"", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString());
        QCOMPARE(backend.conflict(), QString("Test"));
        QFile saved(file);
        QVERIFY(saved.open(QIODevice::ReadOnly));
        QVERIFY(saved.readAll().contains("o.bind(\"Super + Y\", \"echo \\\"hello\\\"\", \"echo \\\"hello\\\"\")"));
        // Already set up, so bindings.lua is left alone.
        QCOMPARE(read(dir.path() + "/bindings.lua"), bindings);
        QVERIFY(backups(dir.path()).isEmpty());
    }

    void firstSaveSetsUpHyprland() {
        QTemporaryDir dir;
        // Mentioning the app isn't loading its file: not in a comment, nor in a
        // binding that opens it. The last line has no line break either.
        const QByteArray bindings = "-- dofile(\"ms-shortcuts.lua\")\n"
                                    "o.bind(\"SUPER + K\", \"Shortcuts\", \"ms-shortcuts\")";
        QVERIFY(write(dir.path() + "/bindings.lua", bindings));
        const QString tool = savingHyprctl(dir.path());
        Backend backend(dir.path(), tool);
        QTRY_VERIFY(!backend.busy());
        backend.capture(Qt::Key_Y, Qt::MetaModifier, 29);
        backend.save("echo hello", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString());
        QVERIFY(read(dir.path() + "/ms-shortcuts.lua").contains("o.bind(\"Super + Y\""));
        const QByteArray updated = read(dir.path() + "/bindings.lua");
        QVERIFY(updated.startsWith(bindings + "\n"));
        QCOMPARE(updated.count("dofile("), 2);
        QVERIFY(updated.contains("/.config/hypr/ms-shortcuts.lua"));
        QCOMPARE(backups(dir.path()).size(), 1);
        QCOMPARE(read(dir.path() + "/" + backups(dir.path()).first()), bindings);

        // The next one only adds its binding.
        backend.capture(Qt::Key_U, Qt::MetaModifier, 30);
        QVERIFY(write(tool, read(tool).replace("\"Y\"", "\"U\"")));
        backend.save("echo again", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString());
        QCOMPARE(read(dir.path() + "/ms-shortcuts.lua").count("o.bind("), 2);
        QCOMPARE(read(dir.path() + "/bindings.lua"), updated);
        QCOMPARE(backups(dir.path()).size(), 1);
    }

    void failedSetupLeavesNoTrace() {
        QTemporaryDir dir;
        const QByteArray bindings = "-- Mine\n";
        QVERIFY(write(dir.path() + "/bindings.lua", bindings));
        QVERIFY(write(dir.path() + "/failure", "1"));
        Backend backend(dir.path(), savingHyprctl(dir.path()));
        QTRY_VERIFY(!backend.busy());
        backend.capture(Qt::Key_Y, Qt::MetaModifier, 29);
        backend.save("echo hello", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString("Error"));
        QCOMPARE(read(dir.path() + "/bindings.lua"), bindings);
        QVERIFY(!QFile::exists(dir.path() + "/ms-shortcuts.lua"));
        QVERIFY(backups(dir.path()).isEmpty());
    }

    void savingNeedsOmarchyLuaBindings() {
        // Omarchy before 4 has bindings.conf instead.
        QTemporaryDir dir;
        Backend backend(dir.path(), savingHyprctl(dir.path()));
        QTRY_VERIFY(!backend.busy());
        backend.capture(Qt::Key_Y, Qt::MetaModifier, 29);
        backend.save("echo hello", {});
        QTRY_VERIFY(!backend.busy());
        QCOMPARE(backend.property("error").toString(), QString("Adding shortcuts requires Omarchy 4 or later"));
        QVERIFY(!QFile::exists(dir.path() + "/ms-shortcuts.lua"));
        QVERIFY(!QFile::exists(dir.path() + "/bindings.lua"));
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n one", "few": "%n few", "many": "%n many", "other": "%n other"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n one"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n few"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n many"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsAndAnswersTheKeyboard() {
        // The app stays in English even when the desktop uses another language.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "es\n"));
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        const auto tool = fakeHyprctl(dir.path());
        QVERIFY(write(dir.path() + "/bindings.lua",
                      "o.bind(\"SUPER + B\", \"Browser\", { launch = \"browser\" })\n"
                      "o.rebind(\"SUPER + F1\", \"Monitor\", \"ddcutil\")\n"));
        QVERIFY(write(dir.path() + "/ms-shortcuts.lua",
                      "o.bind(\"Super + C\", \"Editor\", \"gtk-launch 'editor.desktop'\")\n"
                      "o.bind(\"Super + Z\", \"Custom\", \"echo hello\")\n"));
        QVERIFY(write(dir.path() + "/response.json", R"([
          {"key":"B","modmask":64,"description":"Browser"},
          {"key":"F1","modmask":64,"description":"Monitor"},
          {"key":"C","modmask":64,"description":"Editor"},
          {"key":"Z","modmask":64,"description":"Custom"},
          {"key":"mouse:276","modmask":64,"description":"Toggle floating","dispatcher":"float"},
          {"key":"V","modmask":65,"description":"Toggle floating","dispatcher":"float"}
        ])"));
        Backend backend(dir.path(), tool);
        QTRY_VERIFY(!backend.busy());

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        auto click = [&](const QString &name) {
            auto *button = item(window->contentItem(), name);
            QVERIFY(button);
            const QPoint pos = button->mapToScene(button->boundingRect().center()).toPoint();
            QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, pos);
        };
        auto results = [&] { return window->property("results").toList(); };
        QCOMPARE(results().size(), 5);
        QCOMPARE(item(window->contentItem(), "customTab")->property("text").toString(), QString("Custom commands"));
        click("customTab");
        QCOMPARE(results().size(), 2);
        click("sortButton");
        QCOMPARE(results().first().toMap()["action"].toString(), QString("Custom"));
        click("sortButton");
        QCOMPARE(results().first().toMap()["action"].toString(), QString("Monitor"));
        QTest::keyClick(window, Qt::Key_T, Qt::ControlModifier);
        auto *search = item(window->contentItem(), "search");
        QVERIFY(search);
        search->setProperty("text", "mouse 5");
        QCOMPARE(results().size(), 1);
        const auto keys = results().first().toMap()["keys"].toStringList();
        QCOMPARE(keys, QStringList({"Super + Mouse 5", "Super + Shift + V"}));
        search->setProperty("text", "super+shift+v");
        QCOMPARE(results().size(), 1);
        search->setProperty("text", "");
        QTest::keyClick(window, Qt::Key_N, Qt::ControlModifier);
        auto *dialog = window->findChild<QObject *>("editor");
        QTRY_VERIFY(dialog->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_B, Qt::MetaModifier);
        QCOMPARE(backend.conflict(), QString("Browser"));
        QTest::keyClick(window, Qt::Key_Y, Qt::MetaModifier | Qt::ShiftModifier);
        QCOMPARE(backend.property("chord").toString(), QString("Super + Shift + Y"));
        auto *field = item(window->contentItem(), "command");
        QVERIFY(field);
        QTRY_VERIFY(field->hasActiveFocus());
        // The hint stays inside the field and gives way to the text. Material's
        // own placeholder would float up onto the border.
        auto *hint = item(field, "hint");
        QVERIFY(hint);
        QVERIFY(hint->isVisible());
        QCOMPARE(field->property("placeholderText").toString(), QString());
        QTest::keyClick(window, Qt::Key_A);
        QCOMPARE(field->property("text").toString(), QString("a"));
        QVERIFY(!hint->isVisible());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }
};

QTEST_MAIN(MsShortcutsTests)
#include "ms_shortcuts_tests.moc"
