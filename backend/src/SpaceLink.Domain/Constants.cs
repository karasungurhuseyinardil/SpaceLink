namespace SpaceLink.Domain;

public static class Permissions
{
    public const string DashboardRead = "dashboard.read";
    public const string UsersRead = "users.read";
    public const string UsersManage = "users.manage";
    public const string RolesManage = "roles.manage";
    public const string SettingsManage = "settings.manage";
    public const string VersionsManage = "versions.manage";
    public const string AnnouncementsManage = "announcements.manage";
    public const string AuditRead = "audit.read";
    public const string MessagesManage = "messages.manage";

    public static readonly IReadOnlyList<string> All =
    [
        DashboardRead, UsersRead, UsersManage, RolesManage, SettingsManage,
        VersionsManage, AnnouncementsManage, AuditRead, MessagesManage,
    ];
}

public static class SystemRoles
{
    public const string User = "user";
    public const string Admin = "admin";
    public const string SuperAdmin = "superadmin";
}

/// <summary>What SpaceLink ships: the Android app and the Windows host (setup).</summary>
public static class Platforms
{
    public const string Android = "android";
    public const string Windows = "windows";
    public static readonly IReadOnlyList<string> All = [Android, Windows];
}

public static class AnnouncementLevels
{
    public const string Info = "info";
    public static readonly IReadOnlyList<string> All = ["info", "warning", "critical"];
}

/// <summary>Where an announcement shows: everywhere, on the website, or in one app.</summary>
public static class AnnouncementAudiences
{
    public const string All = "all";
    public static readonly IReadOnlyList<string> Values = ["all", "web", "android", "windows"];
}

public static class ContactStatuses
{
    public const string New = "new";
    public static readonly IReadOnlyList<string> All = ["new", "read", "archived"];
}

public static class SystemSettingKeys
{
    public const string MaintenanceMode = "maintenance_mode";
    public const string DownloadsEnabled = "downloads_enabled";
    public const string SupportEmail = "support_email";
}
