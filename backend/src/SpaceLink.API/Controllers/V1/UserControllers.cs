using Asp.Versioning;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using SpaceLink.Application.Me;

namespace SpaceLink.API.Controllers.V1;

[ApiController]
[ApiVersion(1)]
[Authorize]
[Produces("application/json")]
// Untyped 200: ApiExplorer then documents the action's return type (Task<T>).
[ProducesResponseType(StatusCodes.Status200OK)]
[ProducesResponseType<ProblemDetails>(StatusCodes.Status400BadRequest)]
[ProducesResponseType(StatusCodes.Status401Unauthorized)]
[ProducesResponseType<ProblemDetails>(StatusCodes.Status403Forbidden)]
public abstract class ApiControllerBase : ControllerBase;

[Route("api/v{version:apiVersion}/me")]
public sealed class MeController(IMeService me) : ApiControllerBase
{
    /// <summary>The signed-in admin account: profile, roles and permissions.</summary>
    [HttpGet]
    public Task<MeResponse> Get(CancellationToken ct) => me.GetAsync(ct);
}
