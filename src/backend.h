#pragma once

#include <QEventLoopLocker>
#include <QLockFile>
#include <QObject>
#include <QProcess>
#include <QVariantList>
#include <memory>
#include <optional>

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool preview READ preview CONSTANT)
    Q_PROPERTY(QVariantList rows MEMBER rows NOTIFY changed)
    Q_PROPERTY(QVariantList apps MEMBER apps CONSTANT)
    Q_PROPERTY(QString error MEMBER error NOTIFY changed)
    Q_PROPERTY(QString chord MEMBER chord NOTIFY changed)
    Q_PROPERTY(QString conflict READ conflict NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
  public:
    explicit Backend(const QString &directory = {}, const QString &tool = "hyprctl");
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void capture(int key, int modifiers, int scanCode);
    Q_INVOKABLE void save(const QString &command, const QString &desktopId);
    QString conflict() const;
    bool preview() const { return qEnvironmentVariableIsSet("OMARCHY_LOOK_SCREENSHOT"); }
    bool busy() const { return job != nullptr; }
  signals:
    void changed();
    void saved();

  private:
    void run(const QStringList &args, std::function<void(QByteArray)> done);
    void readBindings(bool verify);
    void finish(const QString &message = {});
    bool writeFile(const QString &file, const QByteArray &contents);
    bool restoreFiles();
    // A file as it was before saving; no contents when it did not exist.
    struct Snapshot {
        QString file;
        std::optional<QByteArray> contents;
    };
    QString path, bindingsPath, backupPath, tool, chord, error, keyName;
    int mask = 0, code = 0;
    QVariantList rows, apps;
    QList<Snapshot> snapshots;
    std::unique_ptr<QLockFile> lock;
    std::unique_ptr<QEventLoopLocker> job;
    bool undoing = false;
};
