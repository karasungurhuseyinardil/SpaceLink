using Asp.Versioning;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using SpaceLink.API.Infrastructure;
using SpaceLink.Application.Public;

namespace SpaceLink.API.Controllers.V1;

[ApiController]
[ApiVersion(1)]
[AllowAnonymous]
[Route("api/v{version:apiVersion}/public")]
[Produces("application/json")]
[ProducesResponseType(StatusCodes.Status200OK)]
[ProducesResponseType<ProblemDetails>(StatusCodes.Status400BadRequest)]
[EnableRateLimiting(RateLimitPolicies.Public)]
public sealed class PublicController(IPublicService publicService) : ControllerBase
{
    /// <summary>For the website: latest Android and Windows releases, announcements, maintenance and download switches.</summary>
    [HttpGet("site-config")]
    public Task<SiteConfigDto> SiteConfig(CancellationToken ct) => publicService.GetSiteConfigAsync(ct);

    /// <summary>For an app: whether an update is available or required, and announcements for it.</summary>
    [HttpGet("app-config")]
    public Task<AppConfigDto> AppConfig([FromQuery] string platform, [FromQuery] int? build, CancellationToken ct) =>
        publicService.GetAppConfigAsync(new AppConfigQuery(platform ?? string.Empty, build), ct);

    /// <summary>Latest published release for a platform (android or windows). 204 when none is published.</summary>
    [HttpGet("releases/latest")]
    [ProducesResponseType<ReleaseDto>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    public async Task<IActionResult> LatestRelease([FromQuery] string platform = "android", CancellationToken ct = default)
    {
        var release = await publicService.GetLatestReleaseAsync(platform, ct);
        return release is null ? NoContent() : Ok(release);
    }

    /// <summary>Counts the download and redirects to the latest file for the platform. 404 when none is available.</summary>
    [HttpGet("download/{platform}")]
    [EnableRateLimiting(RateLimitPolicies.Download)]
    [ProducesResponseType(StatusCodes.Status302Found)]
    [ProducesResponseType<ProblemDetails>(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Download(string platform, CancellationToken ct)
    {
        var url = await publicService.StartDownloadAsync(platform, ct);
        return url is null ? Problem(statusCode: StatusCodes.Status404NotFound, title: "No download is available for this platform.") : Redirect(url);
    }

    [HttpPost("contact")]
    [EnableRateLimiting(RateLimitPolicies.Contact)]
    [ProducesResponseType(StatusCodes.Status202Accepted)]
    public async Task<IActionResult> Contact(ContactRequest request, CancellationToken ct)
    {
        await publicService.SubmitContactAsync(request, ct);
        return Accepted();
    }
}
