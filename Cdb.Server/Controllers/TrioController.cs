using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Cdb.Server.Contracts;
using Cdb.Server.Services;

namespace Cdb.Server.Controllers;

/// <summary>The table for three as a freshly loaded page finds it. Everything that changes it goes over the hub.</summary>
[ApiController]
[Authorize]
[Route("api/trio")]
[Produces("application/json")]
public class TrioController : ControllerBase {

    private readonly ITrioService _trios;
    private readonly ITrioNotifier _notifier;


    public TrioController(ITrioService trios, ITrioNotifier notifier) {
        _trios = trios;
        _notifier = notifier;
    }


    [HttpGet("invitations")]
    [ProducesResponseType<IReadOnlyList<TrioInvitation>>(StatusCodes.Status200OK)]
    public ActionResult<IReadOnlyList<TrioInvitation>> Invitations() {
        return Ok(_trios.InvitationsFor(User.RequireUserId()));
    }


    /// <summary>The table the caller sits at, or 204 when there is none.</summary>
    [HttpGet("table")]
    [ProducesResponseType<TrioState>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    public ActionResult<TrioState> Table() {
        var userId = User.RequireUserId();
        var state = _trios.SessionOf(userId) is TrioSession session ? _notifier.StateFor(session, userId) : null;

        return state == null ? NoContent() : Ok(state);
    }
}
