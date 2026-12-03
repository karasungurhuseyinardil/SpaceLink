using FluentValidation;
using Microsoft.EntityFrameworkCore;
using SpaceLink.Application.Common;
using SpaceLink.Application.SystemSettings;
using SpaceLink.Domain;
using SpaceLink.Domain.Entities;

namespace SpaceLink.Application.Public;

public record ReleaseDto(
    Guid Id,
    string Platform,
    string Version,
    int BuildNumber,
    int MinSupportedBuild,
    string? DownloadUrl,
    long? FileSizeBytes,
    string? Sha256,
    string? ReleaseNotes,
    DateTimeOffset? PublishedAt,
    string? ReleaseNotesEn);

public record AnnouncementDto(Guid Id, string Title, string Body, string Level, string Audience, DateTimeOffset StartsAt, DateTimeOffset? EndsAt);

/// <summary>What the website (and later the apps) need at start: latest releases, announcements, switches.</summary>
public record SiteConfigDto(
    bool MaintenanceMode,
    bool DownloadsEnabled,
    IReadOnlyList<ReleaseDto> Releases,
    IReadOnlyList<AnnouncementDto> Announcements,
    string SupportEmail);

/// <summary>For an app checking for updates: is its build older than the latest (or than the minimum supported)?</summary>
public record AppConfigDto(bool MaintenanceMode, bool UpdateRequired, bool UpdateAvailable, ReleaseDto? LatestRelease, IReadOnlyList<AnnouncementDto> Announcements);

public record AppConfigQuery(string Platform, int? Build);

public record ContactRequest(string Name, string Email, string Subject, string Message, string? Website);

public class AppConfigQueryValidator : AbstractValidator<AppConfigQuery>
{
    public AppConfigQueryValidator()
    {
        RuleFor(x => x.Platform).OneOfRequired(Platforms.All);
        RuleFor(x => x.Build).GreaterThan(0).When(x => x.Build is not null);
    }
}

public class ContactRequestValidator : AbstractValidator<ContactRequest>
{
    public ContactRequestValidator()
    {
        RuleFor(x => x.Name).NotEmpty().MaximumLength(100);
        RuleFor(x => x.Email).NotEmpty().EmailAddress().MaximumLength(254);
        RuleFor(x => x.Subject).NotEmpty().MaximumLength(150);
        RuleFor(x => x.Message).NotEmpty().MinimumLength(10).MaximumLength(5000);
    }
}

public interface IPublicService
{
    Task<SiteConfigDto> GetSiteConfigAsync(CancellationToken ct);
    Task<AppConfigDto> GetAppConfigAsync(AppConfigQuery query, CancellationToken ct);
    Task<ReleaseDto?> GetLatestReleaseAsync(string platform, CancellationToken ct);

    /// <summary>Counts a download of the latest release and returns where the file is; null when there is none.</summary>
    Task<string?> StartDownloadAsync(string platform, CancellationToken ct);

    Task SubmitContactAsync(ContactRequest request, CancellationToken ct);
}

public sealed class PublicService(
    IAppDbContext db,
    ISystemSettingsProvider systemSettings,
    IRequestValidator validator,
    TimeProvider clock) : IPublicService
{
    public async Task<SiteConfigDto> GetSiteConfigAsync(CancellationToken ct)
    {
        var settings = await systemSettings.GetAsync(ct);
        var releases = new List<ReleaseDto>();
        foreach (var platform in Platforms.All)
        {
            if (await GetLatestReleaseAsync(platform, ct) is { } release) releases.Add(release);
        }

        return new SiteConfigDto(
            settings.MaintenanceMode,
            settings.DownloadsEnabled,
            releases,
            await ActiveAnnouncementsAsync("web", ct),
            settings.SupportEmail);
    }

    public async Task<AppConfigDto> GetAppConfigAsync(AppConfigQuery query, CancellationToken ct)
    {
        await validator.ValidateAsync(query, ct);
        var settings = await systemSettings.GetAsync(ct);
        var latest = await GetLatestReleaseAsync(query.Platform, ct);
        return new AppConfigDto(
            settings.MaintenanceMode,
            UpdateRequired: latest is not null && query.Build is { } b1 && b1 < latest.MinSupportedBuild,
            UpdateAvailable: latest is not null && query.Build is { } b2 && b2 < latest.BuildNumber,
            latest,
            await ActiveAnnouncementsAsync(query.Platform, ct));
    }

    public Task<ReleaseDto?> GetLatestReleaseAsync(string platform, CancellationToken ct) =>
        db.AppVersions.AsNoTracking()
            .Where(v => v.Platform == platform && v.IsPublished && v.DownloadUrl != null)
            .OrderByDescending(v => v.BuildNumber)
            .Select(v => new ReleaseDto(v.Id, v.Platform, v.Version, v.BuildNumber, v.MinSupportedBuild, v.DownloadUrl,
                v.FileSizeBytes, v.Sha256, v.ReleaseNotes, v.PublishedAt, v.ReleaseNotesEn))
            .FirstOrDefaultAsync(ct);

    public async Task<string?> StartDownloadAsync(string platform, CancellationToken ct)
    {
        if (!Platforms.All.Contains(platform)) throw new NotFoundException("Release");
        var settings = await systemSettings.GetAsync(ct);
        if (!settings.DownloadsEnabled) return null;

        var release = await GetLatestReleaseAsync(platform, ct);
        if (release?.DownloadUrl is null) return null;

        db.DownloadEvents.Add(new DownloadEvent { Id = Guid.NewGuid(), AppVersionId = release.Id, Platform = platform });
        await db.SaveChangesAsync(ct);
        return release.DownloadUrl;
    }

    public async Task SubmitContactAsync(ContactRequest request, CancellationToken ct)
    {
        // Honeypot: real users never fill the hidden "website" field. Pretend success for bots.
        if (!string.IsNullOrWhiteSpace(request.Website)) return;

        await validator.ValidateAsync(request, ct);
        db.ContactMessages.Add(new ContactMessage
        {
            Id = Guid.NewGuid(),
            Name = request.Name.Trim(),
            Email = request.Email.Trim(),
            Subject = request.Subject.Trim(),
            Message = request.Message.Trim(),
        });
        await db.SaveChangesAsync(ct);
    }

    private async Task<IReadOnlyList<AnnouncementDto>> ActiveAnnouncementsAsync(string audience, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        return await db.Announcements.AsNoTracking()
            .Where(a => a.IsActive && a.StartsAt <= now && (a.EndsAt == null || a.EndsAt > now)
                        && (a.Audience == AnnouncementAudiences.All || a.Audience == audience))
            .OrderByDescending(a => a.StartsAt)
            .Take(5)
            .Select(a => new AnnouncementDto(a.Id, a.Title, a.Body, a.Level, a.Audience, a.StartsAt, a.EndsAt))
            .ToListAsync(ct);
    }
}
