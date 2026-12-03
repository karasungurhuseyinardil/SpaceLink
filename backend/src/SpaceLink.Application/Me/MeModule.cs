using Microsoft.EntityFrameworkCore;
using SpaceLink.Application.Access;
using SpaceLink.Application.Common;

namespace SpaceLink.Application.Me;

/// <summary>
/// The signed-in account. SpaceLink's apps have no accounts; only admin panel users sign in, and
/// the panel lets someone in only when this returns at least one permission.
/// </summary>
public record MeResponse(
    Guid Id,
    string Email,
    string? DisplayName,
    DateTimeOffset CreatedAt,
    IReadOnlyList<string> Roles,
    IReadOnlyList<string> Permissions);

public interface IMeService
{
    Task<MeResponse> GetAsync(CancellationToken ct);
}

public sealed class MeService(IAppDbContext db, ICurrentUser currentUser, IUserAccessService access) : IMeService
{
    public async Task<MeResponse> GetAsync(CancellationToken ct)
    {
        var uid = currentUser.UserId;
        var profile = await db.Profiles.AsNoTracking().FirstOrDefaultAsync(p => p.Id == uid, ct)
            ?? throw new NotFoundException("Profile");
        var userAccess = await access.GetAsync(uid, ct) ?? throw new NotFoundException("Profile");
        return new MeResponse(profile.Id, profile.Email, profile.DisplayName, profile.CreatedAt, userAccess.Roles, userAccess.Permissions);
    }
}
