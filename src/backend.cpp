#include "backend.h"
#include <QCollator>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <xkbcommon/xkbcommon.h>
#undef signals
#include <gio/gdesktopappinfo.h>
#define signals Q_SIGNALS

namespace {
QString combo(int mask, QString key) {
    const QStringList names{"Shift", "Caps", "Ctrl", "Alt", "Mod2", "Mod3", "Super", "Mod5"};
    QStringList parts;
    for (int i : {6, 2, 3, 0, 1, 4, 5, 7})
        if (mask & (1 << i))
            parts << names[i];
    if (key.size() == 1)
        key = key.toUpper();
    parts << key;
    return parts.join(" + ");
}

QString displayKey(QString name, int code) {
    if (code >= 10 && code <= 19)
        return QString::number((code - 9) % 10);
    if (code) {
        static const QHash<int, QString> symbols{{20, "-"}, {21, "="}, {34, "["}, {35, "]"}, {49, "`"}};
        return symbols.value(code, "code:" + QString::number(code));
    }
    if (name.compare("RETURN", Qt::CaseInsensitive) == 0)
        return "Enter";
    if (name.compare("SPACE", Qt::CaseInsensitive) == 0)
        return "Space";
    if (name.compare("ESCAPE", Qt::CaseInsensitive) == 0)
        return "Esc";
    if (name.startsWith("XF86"))
        return name.mid(4);
    if (name.size() > 1 && name == name.toUpper())
        return name.left(1) + name.mid(1).toLower();
    return name;
}

QString luaString(QString s) {
    s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r");
    return "\"" + s + "\"";
}

// Hyprland reports the description and an opaque dispatcher ID. Match the
// literal command bindings in the two user files by both chord and label.
QString commandId(QString keys, const QString &label) {
    return keys.remove(QRegularExpression("\\s+")).toCaseFolded() + "\n" + label;
}

QSet<QString> userCommands(const QString &directory) {
    static const QRegularExpression binding(
        "^\\s*o\\.(?:re)?bind\\s*\\(\\s*\"([^\"]+)\"\\s*,\\s*"
        "(\"(?:\\\\.|[^\"\\\\])*\")\\s*,\\s*\"((?:\\\\.|[^\"\\\\])*)\"");
    QSet<QString> commands;
    for (const QString &name : QStringList{"bindings.lua", "ms-shortcuts.lua"}) {
        QFile file(directory + "/" + name);
        if (!file.open(QIODevice::ReadOnly))
            continue;
        while (!file.atEnd()) {
            const auto match = binding.match(QString::fromUtf8(file.readLine()));
            if (match.hasMatch() && !match.captured(3).startsWith("gtk-launch "))
                commands.insert(commandId(match.captured(1), match.captured(2)));
        }
    }
    return commands;
}

QString shellQuote(QString s) { return "'" + s.replace("'", "'\\''") + "'"; }
} // namespace

Backend::Backend(const QString &directory, const QString &tool)
    : path((directory.isEmpty() ? QDir::homePath() + "/.config/hypr" : directory) + "/ms-shortcuts.lua"),
      tool(tool) {
    GList *list = g_app_info_get_all();
    for (auto *item = list; item; item = item->next) {
        auto *app = G_APP_INFO(item->data);
        if (!g_app_info_should_show(app) || !g_app_info_get_id(app))
            continue;
        apps << QVariantMap{{"name", QString::fromUtf8(g_app_info_get_display_name(app))},
                            {"id", QString::fromUtf8(g_app_info_get_id(app))}};
    }
    g_list_free_full(list, g_object_unref);
    QCollator collator;
    std::sort(apps.begin(), apps.end(), [&](const QVariant &a, const QVariant &b) {
        return collator.compare(a.toMap()["name"].toString(), b.toMap()["name"].toString()) < 0;
    });
    refresh();
}

void Backend::capture(int key, int modifiers, int scanCode) {
    if (busy())
        return;
    chord.clear();
    error.clear();
    mask = 0;
    code = 0;
    if (modifiers & Qt::MetaModifier)
        mask |= 64;
    if (modifiers & Qt::ControlModifier)
        mask |= 4;
    if (modifiers & Qt::AltModifier)
        mask |= 8;
    if (modifiers & Qt::ShiftModifier)
        mask |= 1;
    keyName = QKeySequence(key).toString();
    if (key == Qt::Key_Backtab)
        keyName = "Tab";
    if (key == Qt::Key_Return)
        keyName = "Return";
    if (key == Qt::Key_Escape)
        keyName = "Escape";
    if (key == Qt::Key_Space)
        keyName = "space";
    if (key == Qt::Key_Delete)
        keyName = "Delete";
    if (key == Qt::Key_Insert)
        keyName = "Insert";
    if (key == Qt::Key_PageUp)
        keyName = "Page_Up";
    if (key == Qt::Key_PageDown)
        keyName = "Page_Down";
    if (key == Qt::Key_Enter)
        keyName = "KP_Enter";
    const auto sym = xkb_keysym_from_name(keyName.toUtf8(), XKB_KEYSYM_CASE_INSENSITIVE);
    if (!sym && keyName.size() == 1) {
        char name[64];
        xkb_keysym_get_name(xkb_utf32_to_keysym(keyName.at(0).unicode()), name, sizeof name);
        keyName = QString::fromLatin1(name);
    }
    if (scanCode > 0)
        code = scanCode;
    else if (key >= Qt::Key_0 && key <= Qt::Key_9)
        code = 10 + (key - Qt::Key_0 + 9) % 10;
    if ((mask || (key >= Qt::Key_F1 && key <= Qt::Key_F35)) &&
        xkb_keysym_from_name(keyName.toUtf8(), XKB_KEYSYM_CASE_INSENSITIVE))
        chord = combo(mask, displayKey(keyName, 0));
    else if (key)
        error = tr("Use Super, Ctrl, Alt or Shift");
    emit changed();
}

QString Backend::conflict() const {
    if (chord.isEmpty())
        return {};
    for (const auto &row : rows) {
        const auto b = row.toMap();
        if (b["mask"].toInt() != mask || !b["submap"].toString().isEmpty())
            continue;
        if (b["key"].toString().compare(keyName, Qt::CaseInsensitive) == 0 ||
            (code && code == b["code"].toInt()) || b["all"].toBool())
            return b["action"].toString();
    }
    return {};
}

void Backend::run(const QStringList &args, std::function<void(QByteArray)> done) {
    auto *process = new QProcess(this);
    QTimer::singleShot(5000, process, [process] { process->kill(); });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) {
            process->deleteLater();
            finish(tr("Cannot start hyprctl"));
        }
    });
    connect(process, &QProcess::finished, this,
            [this, process, done](int status, QProcess::ExitStatus result) {
                process->deleteLater();
                if (status || result != QProcess::NormalExit) {
                    finish(tr("Hyprland did not respond"));
                    return;
                }
                done(process->readAllStandardOutput());
            });
    process->start(tool, args);
}

void Backend::refresh() {
    if (busy())
        return;
    job = std::make_unique<QEventLoopLocker>();
    readBindings(false);
}

void Backend::readBindings(bool verify) {
    run({"-j", "binds"}, [this, verify](QByteArray bytes) {
        const auto doc = QJsonDocument::fromJson(bytes);
        if (!doc.isArray()) {
            finish(tr("Cannot read shortcuts"));
            return;
        }
        const auto commands = userCommands(QFileInfo(path).absolutePath());
        rows.clear();
        for (const auto &entry : doc.array()) {
            const auto b = entry.toObject();
            const QString key = b["key"].toString();
            const int code = b["keycode"].toInt();
            const int mask = b["modmask"].toInt();
            const QString submap = b["submap"].toString();
            QString action = b["description"].toString();
            if (action.isEmpty()) {
                action = b["dispatcher"].toString();
                if (action.startsWith("HL.Dispatcher("))
                    action = action.mid(14).chopped(1);
                if (action == "exec_cmd")
                    action = tr("Command");
                if (action.isEmpty())
                    action = tr("Shortcut");
            }
            if (!submap.isEmpty())
                action += " · " + submap;
            QString display = displayKey(key, code);
            if (key.startsWith("mouse:")) {
                const int button = key.mid(6).toInt();
                if (button >= 272 && button <= 279)
                    display = tr("Mouse %1").arg(button - 271);
            } else if (key == "mouse_down") {
                display = tr("Scroll down");
            } else if (key == "mouse_up") {
                display = tr("Scroll up");
            }
            const QString keys = combo(mask, display);
            const bool custom = submap.isEmpty() && commands.contains(commandId(
                combo(mask, key), luaString(b["description"].toString())));
            rows << QVariantMap{{"keys", keys},
                                {"group", b["description"].toString().isEmpty()
                                              ? QString()
                                              : b["dispatcher"].toString() + "\n" + action},
                                {"custom", custom},
                                {"action", action},
                                {"key", key},
                                {"mask", mask},
                                {"code", code},
                                {"submap", submap},
                                {"all", b["catch_all"].toBool()}};
        }
        std::stable_sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap()["keys"].toString().compare(b.toMap()["keys"].toString(), Qt::CaseInsensitive) <
                   0;
        });
        if (verify && conflict().isEmpty()) {
            finish(tr("Hyprland did not load the shortcut"));
            return;
        }
        finish();
    });
}

bool Backend::writeFile(const QByteArray &contents) {
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size() && file.commit();
}

void Backend::save(const QString &command, const QString &desktopId) {
    if (busy() || chord.isEmpty() || !conflict().isEmpty())
        return;
    QString action = command.trimmed(), label = desktopId.isEmpty() ? action : QString();
    if (!desktopId.isEmpty()) {
        if (QStandardPaths::findExecutable("gtk-launch").isEmpty()) {
            error = tr("Cannot find gtk-launch");
            emit changed();
            return;
        }
        for (const auto &app : apps)
            if (app.toMap()["id"] == desktopId)
                label = app.toMap()["name"].toString();
        if (label.isEmpty())
            return;
        action = "gtk-launch " + shellQuote(desktopId);
    }
    if (action.isEmpty())
        return;
    job = std::make_unique<QEventLoopLocker>();
    lock = std::make_unique<QLockFile>(path + ".lock");
    QFile file(path);
    if (!lock->tryLock(0) || !file.open(QIODevice::ReadOnly)) {
        finish(tr("Cannot open ms-shortcuts.lua"));
        return;
    }
    original = file.readAll();
    if (file.error() != QFile::NoError) {
        original.clear();
        finish(tr("Cannot open ms-shortcuts.lua"));
        return;
    }
    file.close();
    const QString keys = combo(mask, keyName);
    const QString line =
        "o.bind(" + luaString(keys) + ", " + luaString(label) + ", " + luaString(action) + ")\n";
    if (!writeFile(original + (original.endsWith('\n') ? "" : "\n") + line.toUtf8())) {
        original.clear();
        finish(tr("Cannot save ms-shortcuts.lua"));
        return;
    }
    emit changed();
    run({"reload"}, [this](QByteArray response) {
        if (response.trimmed() != "ok") {
            finish(tr("Cannot reload Hyprland"));
            return;
        }
        run({"configerrors"}, [this](QByteArray errors) {
            if (!errors.trimmed().isEmpty())
                finish(QString::fromUtf8(errors).trimmed());
            else
                readBindings(true);
        });
    });
}

void Backend::finish(const QString &message) {
    const bool saving = lock && lock->isLocked() && !original.isNull();
    if (saving && !message.isEmpty() && !undoing) {
        undoing = true;
        if (writeFile(original)) {
            run({"reload"}, [this, message](QByteArray) { finish(message); });
            return;
        }
        error = tr("Check ms-shortcuts.lua");
    } else {
        error = message;
    }
    original.clear();
    undoing = false;
    lock.reset();
    job.reset();
    emit changed();
    if (saving && error.isEmpty())
        emit saved();
}
