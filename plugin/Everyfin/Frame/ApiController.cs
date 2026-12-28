using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>What apps and the page of settings ask the plugin. All of it is in docs/plugin.md.</summary>
[Authorize]
[ApiExplorerSettings(IgnoreApi = true)]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[Route("everyfin/api")]
public sealed class ApiController(Features features, IAuthorizationService rights) : ControllerBase
{
    // Jellyfin's own name for it.
    private const string Administrators = "RequiresElevation";

    [HttpGet("about")]
    public async Task<IActionResult> GetAbout() =>
        Person.Find(User) is { } person ? Say(await features.Describe(person)) : StatusCode(StatusCodes.Status403Forbidden);

    [HttpGet("settings")]
    [Authorize(Policy = Administrators)]
    public async Task<IActionResult> GetSettings() => Say(await features.GetSettings());

    [HttpPost("settings/{feature}/test")]
    [Authorize(Policy = Administrators)]
    public async Task<IActionResult> TestSettings(string feature, [FromBody] JsonElement settings)
    {
        if (!ModelState.IsValid)
        {
            return BadRequest();
        }

        return await features.Find(feature) is { } found && await found.TestSettings(settings) is { } answer ? Say(answer) : NotFound();
    }

    [HttpPost("settings/{feature}")]
    [Authorize(Policy = Administrators)]
    public async Task<IActionResult> SaveSettings(string feature, [FromBody] JsonElement settings)
    {
        if (!ModelState.IsValid)
        {
            return BadRequest();
        }

        var (isOn, problem) = await features.SaveSettings(feature, settings);
        return isOn ? Say(new { problem }) : NotFound();
    }

    [HttpDelete("settings")]
    [Authorize(Policy = Administrators)]
    public async Task<IActionResult> DeleteEverything() => Say(new { problem = await features.DeleteEverything() });

    [Route("{feature}/{**path}")]
    public async Task<IActionResult> Answer(string feature, string? path)
    {
        if (await features.Find(feature) is not { } found || found.Find(Request.Method, path ?? "", HttpContext) is not { } address)
        {
            return NotFound();
        }

        var isAllowed = address.Who == Who.Administrators
            ? (await rights.AuthorizeAsync(User, Administrators)).Succeeded
            : Person.Find(User) is not null;
        if (!isAllowed)
        {
            return StatusCode(StatusCodes.Status403Forbidden);
        }

        await found.Answer(address, HttpContext);
        return new EmptyResult();
    }

    // Jellyfin writes names as C# has them, and leaves out what is empty.
    private static JsonResult Say(object content) => new(content, JsonSerializerOptions.Web);
}
