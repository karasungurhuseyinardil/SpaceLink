namespace SpaceLink.Domain.Entities;

public class SystemSetting
{
    public Guid Id { get; set; }
    public string Key { get; set; } = string.Empty;
    /// <summary>JSON value (jsonb).</summary>
    public string Value { get; set; } = "null";
    public string? Description { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public Guid? UpdatedBy { get; set; }
}

public class AppVersion
{
    public Guid Id { get; set; }
    public string Platform { get; set; } = string.Empty;
    public string Version { get; set; } = string.Empty;
    public int BuildNumber { get; set; }
    public int MinSupportedBuild { get; set; } = 1;
    public string? DownloadUrl { get; set; }
    public long? FileSizeBytes { get; set; }
    /// <summary>SHA-256 of the uploaded file (lowercase hex), shown next to the download.</summary>
    public string? Sha256 { get; set; }
    /// <summary>Release notes in Turkish (also the fallback when the English text is empty).</summary>
    public string? ReleaseNotes { get; set; }
    /// <summary>Release notes in English.</summary>
    public string? ReleaseNotesEn { get; set; }
    public bool IsPublished { get; set; }
    public DateTimeOffset? PublishedAt { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

public class Announcement
{
    public Guid Id { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public string Level { get; set; } = AnnouncementLevels.Info;
    public string Audience { get; set; } = AnnouncementAudiences.All;
    public DateTimeOffset StartsAt { get; set; }
    public DateTimeOffset? EndsAt { get; set; }
    public bool IsActive { get; set; } = true;
    public Guid? CreatedBy { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

public class ContactMessage
{
    public Guid Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Subject { get; set; } = string.Empty;
    public string Message { get; set; } = string.Empty;
    public string Status { get; set; } = ContactStatuses.New;
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

public class AuditLog
{
    public Guid Id { get; set; }
    public Guid? UserId { get; set; }
    public string Action { get; set; } = string.Empty;
    public string Entity { get; set; } = string.Empty;
    public string? EntityId { get; set; }
    public string? Description { get; set; }
    /// <summary>JSON metadata (jsonb).</summary>
    public string? Metadata { get; set; }
    public string? IpAddress { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
}

/// <summary>One click on a download button (no personal data: no IP, no user).</summary>
public class DownloadEvent
{
    public Guid Id { get; set; }
    public Guid AppVersionId { get; set; }
    public string Platform { get; set; } = string.Empty;
    public DateTimeOffset CreatedAt { get; set; }
}
