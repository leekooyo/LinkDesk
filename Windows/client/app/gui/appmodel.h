#pragma once

#include "backend/boxartmanager.h"
#include "backend/computermanager.h"
#include "streaming/session.h"

#include <QAbstractListModel>

class AppModel : public QAbstractListModel
{
    Q_OBJECT

    enum Roles
    {
        NameRole = Qt::UserRole,
        RunningRole,
        BoxArtRole,
        HiddenRole,
        AppIdRole,
        DirectLaunchRole,
        AppCollectorGameRole,
    };

public:
    Q_PROPERTY(int desktopAppId READ desktopAppId NOTIFY shortcutsChanged)
    Q_PROPERTY(QVariantList quickLaunchApps READ quickLaunchApps NOTIFY shortcutsChanged)

    explicit AppModel(QObject *parent = nullptr);

    // Must be called before any QAbstractListModel functions
    Q_INVOKABLE void initialize(ComputerManager* computerManager, const QString& computerId, bool showHiddenGames);

    Q_INVOKABLE Session* createSessionForApp(int appIndex);
    Q_INVOKABLE int indexForAppId(int appId) const;
    Q_INVOKABLE QString nameForAppId(int appId) const;
    Q_INVOKABLE void setDesktopAppId(int appId);
    Q_INVOKABLE void toggleQuickLaunch(int appId);

    Q_INVOKABLE int getDirectLaunchAppIndex();

    Q_INVOKABLE int getRunningAppId();

    Q_INVOKABLE QString getRunningAppName();

    Q_INVOKABLE void quitRunningApp();

    Q_INVOKABLE void setAppHidden(int appIndex, bool hidden);

    Q_INVOKABLE void setAppDirectLaunch(int appIndex, bool directLaunch);

    QVariant data(const QModelIndex &index, int role) const override;

    int rowCount(const QModelIndex &parent) const override;

    virtual QHash<int, QByteArray> roleNames() const override;

private slots:
    void handleComputerStateChanged(NvComputer* computer);

    void handleBoxArtLoaded(NvComputer* computer, NvApp app, QUrl image);

signals:
    void computerLost();
    void shortcutsChanged();

private:
    int desktopAppId() const;
    QVariantList quickLaunchApps() const;
    void saveShortcuts() const;
    void updateAppList(QVector<NvApp> newList);

    QVector<NvApp> getVisibleApps(const QVector<NvApp>& appList);

    bool isAppCurrentlyVisible(const NvApp& app);

    NvComputer* m_Computer = nullptr;
    BoxArtManager m_BoxArtManager;
    ComputerManager* m_ComputerManager;
    QVector<NvApp> m_VisibleApps, m_AllApps;
    int m_CurrentGameId = 0;
    bool m_ShowHiddenGames;
    int m_DesktopAppId = -1;
    QList<int> m_QuickLaunchIds;
};
