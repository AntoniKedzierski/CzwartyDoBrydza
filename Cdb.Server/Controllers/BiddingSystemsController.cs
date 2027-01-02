using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Cdb.Engine;
using Cdb.Engine.Documents;
using Cdb.Server.Contracts;
using Cdb.Server.Services;

namespace Cdb.Server.Controllers;

/// <summary>
/// CRUD over bidding systems authored in the web Bidding Browser. The request/response types are the documents of the engine contract,
/// so the OpenAPI document is the single source of truth for the TypeScript models.
/// </summary>
/// <remarks>
/// Systems are addressed by id rather than by name, because names are no longer stable identifiers: the manage page renames
/// them, and a fork legitimately carries the same name as the seed it came from.
/// </remarks>
[ApiController]
[Authorize]
[Route("api/bidding-systems")]
[Produces("application/json")]
public class BiddingSystemsController : ControllerBase {

    private readonly IBiddingSystemStore _store;
    private readonly ISeedExporter _seedExporter;
    private readonly ISystemEditor _editor;


    public BiddingSystemsController(IBiddingSystemStore store, ISeedExporter seedExporter, ISystemEditor editor) {
        _store = store;
        _seedExporter = seedExporter;
        _editor = editor;
    }


    /// <summary>
    /// Writes the seed files back out after a change that touched them, so a developer's edits reach the working copy without
    /// a separate command and can simply be committed.
    /// </summary>
    /// <remarks>
    /// Only an administrator can write a seed - that is what <c>CanWrite</c> allows - so their writes are exactly the ones the
    /// files have to follow. The exporter reports itself unavailable on a Release build, where the files are the input and
    /// never the output, which is what keeps a deployed server from touching them.
    /// </remarks>
    private async Task ExportSeedsAsync(CancellationToken cancellationToken) {
        if (User.IsAdmin() && _seedExporter.IsAvailable) {
            await _seedExporter.ExportAllAsync(cancellationToken);
        }
    }


    /// <summary>The systems the caller works on: the seeds for an administrator, their own systems for anyone else.</summary>
    [HttpGet]
    [ProducesResponseType<IReadOnlyList<BiddingSystemSummary>>(StatusCodes.Status200OK)]
    public async Task<ActionResult<IReadOnlyList<BiddingSystemSummary>>> List(CancellationToken cancellationToken) {
        return Ok(await _store.ListAsync(User.RequireUserId(), User.IsAdmin(), cancellationToken));
    }


    /// <summary>The seed catalogue. Readable by everyone so a plain account can pick one to fork.</summary>
    [HttpGet("seeds")]
    [ProducesResponseType<IReadOnlyList<BiddingSystemSummary>>(StatusCodes.Status200OK)]
    public async Task<ActionResult<IReadOnlyList<BiddingSystemSummary>>> ListSeeds(CancellationToken cancellationToken) {
        return Ok(await _store.ListSeedsAsync(cancellationToken));
    }


    [HttpGet("{id:guid}")]
    [ProducesResponseType<BiddingSystem>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<BiddingSystem>> Get(Guid id, CancellationToken cancellationToken) {
        var operation = await _store.GetAsync(id, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        return operation.Result == SystemAccessResult.Success ? Ok(operation.Value) : Problem(operation.Result);
    }


    /// <summary>What the system plays, read off its tree: openings, conventions and the agreements written down by the author.</summary>
    [HttpGet("{id:guid}/digest")]
    [ProducesResponseType<SystemDigest>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<SystemDigest>> Digest(Guid id, CancellationToken cancellationToken) {
        var operation = await _store.GetAsync(id, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        return operation.Result == SystemAccessResult.Success ? Ok(SystemDigestBuilder.Build(id, operation.Value!)) : Problem(operation.Result);
    }


    [HttpPost]
    [ProducesResponseType<BiddingSystemSummary>(StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<ActionResult<BiddingSystemSummary>> Create([FromBody] SaveSystemRequest request, CancellationToken cancellationToken) {
        if (string.IsNullOrWhiteSpace(request.Name)) {
            return BadRequest("System name is required.");
        }

        var operation = await _store.CreateAsync(request.Name.Trim(), request.System, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        if (operation.Result != SystemAccessResult.Success) {
            return Problem(operation.Result);
        }

        await ExportSeedsAsync(cancellationToken);
        return CreatedAtAction(nameof(Get), new { id = operation.Value!.Id }, operation.Value);
    }


    [HttpPut("{id:guid}")]
    [ProducesResponseType<BiddingSystemSummary>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<BiddingSystemSummary>> Save(Guid id, [FromBody] BiddingSystem system, CancellationToken cancellationToken) {
        var operation = await _store.SaveAsync(id, system, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        if (operation.Result != SystemAccessResult.Success) {
            return Problem(operation.Result);
        }

        await ExportSeedsAsync(cancellationToken);
        return Ok(operation.Value);
    }


    [HttpPut("{id:guid}/name")]
    [ProducesResponseType<BiddingSystemSummary>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<ActionResult<BiddingSystemSummary>> Rename(Guid id, [FromBody] RenameSystemRequest request, CancellationToken cancellationToken) {
        if (string.IsNullOrWhiteSpace(request.Name)) {
            return BadRequest("System name is required.");
        }

        var operation = await _store.RenameAsync(id, request.Name.Trim(), User.RequireUserId(), User.IsAdmin(), cancellationToken);
        if (operation.Result != SystemAccessResult.Success) {
            return Problem(operation.Result);
        }

        // A rename moves the file too: the exporter names files after the systems and clears away the ones left behind.
        await ExportSeedsAsync(cancellationToken);
        return Ok(operation.Value);
    }


    [HttpDelete("{id:guid}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Delete(Guid id, CancellationToken cancellationToken) {
        var result = await _store.DeleteAsync(id, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        if (result != SystemAccessResult.Success) {
            return Problem(result);
        }

        await ExportSeedsAsync(cancellationToken);
        return NoContent();
    }


    /// <summary>Takes a private copy of a seed. The copy remembers which seed it came from, so later seed edits can be offered.</summary>
    [HttpPost("{id:guid}/fork")]
    [ProducesResponseType<BiddingSystemSummary>(StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<BiddingSystemSummary>> Fork(Guid id, CancellationToken cancellationToken) {
        var operation = await _store.ForkAsync(id, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        if (operation.Result != SystemAccessResult.Success) {
            return Problem(operation.Result);
        }

        return CreatedAtAction(nameof(Get), new { id = operation.Value!.Id }, operation.Value);
    }


    /// <summary>Replaces a fork's tree with the seed's current one, discarding whatever the owner changed in their copy.</summary>
    [HttpPost("{id:guid}/refork")]
    [ProducesResponseType<BiddingSystemSummary>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status403Forbidden)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<BiddingSystemSummary>> Refork(Guid id, CancellationToken cancellationToken) {
        var operation = await _store.ReforkAsync(id, User.RequireUserId(), User.IsAdmin(), cancellationToken);
        return operation.Result == SystemAccessResult.Success ? Ok(operation.Value) : Problem(operation.Result);
    }


    [HttpPost("validate")]
    [ProducesResponseType<IReadOnlyList<ValidationIssue>>(StatusCodes.Status200OK)]
    public ActionResult<IReadOnlyList<ValidationIssue>> Validate([FromBody] BiddingSystem system) {
        return Edited(() => _editor.Validate(system));
    }


    /// <summary>Generates the tree from rules without saving it. Hand made changes survive unless the new rules change the same bid.</summary>
    [HttpPost("generate")]
    [ProducesResponseType<GenerateSystemResponse>(StatusCodes.Status200OK)]
    public ActionResult<GenerateSystemResponse> Generate([FromBody] GenerateSystemRequest request) {
        return Edited(() => {
            var generated = _editor.Generate(request.System, request.Rules);
            return new GenerateSystemResponse(generated.System, generated.Conflicts);
        });
    }


    /// <summary>A null inside a list of the document gets past the model binding, and the engine is the one to refuse it.</summary>
    private ActionResult<T> Edited<T>(Func<T> edit) {
        try {
            return Ok(edit());
        }
        catch (EngineException exception) when (exception.Error == EngineError.InvalidSystem) {
            return Problem("Dokument systemu jest uszkodzony.", statusCode: StatusCodes.Status400BadRequest);
        }
    }


    private ObjectResult Problem(SystemAccessResult result) => result switch {
        SystemAccessResult.NotFound => Problem("Nie znaleziono systemu.", statusCode: StatusCodes.Status404NotFound),
        SystemAccessResult.Forbidden => Problem("Nie masz uprawnień do tego systemu.", statusCode: StatusCodes.Status403Forbidden),
        SystemAccessResult.NameTaken => Problem("System o tej nazwie już istnieje.", statusCode: StatusCodes.Status409Conflict),
        SystemAccessResult.NotAFork => Problem("Ten system nie pochodzi z seeda.", statusCode: StatusCodes.Status409Conflict),
        _ => Problem("Nieoczekiwany błąd.", statusCode: StatusCodes.Status500InternalServerError)
    };
}
