using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Simple;

/// <summary>A null place is empty. A filled one with no fixed title follows what this person last watched.</summary>
internal sealed record Place(Guid? Title, Guid By, string Name, DateTime At, string? Words, long Stamp, bool Opened);

internal sealed record Page(bool On, string Subtitles, long Rev, Place?[] Places)
{
    public static Page Empty { get; } = new(false, "off", 0, new Place?[6]);

    public Page With(int number, Place? place)
    {
        Place?[] places = [.. Places];
        places[number - 1] = place;
        return this with { Places = places };
    }
}

/// <summary>One note per account. Only a change to the shared page advances its revision.</summary>
internal sealed class Pages(Kept kept, ILogger<Pages> logger)
{
    private const string Name = "simple";
    private readonly Lock _turn = new();
    private readonly Dictionary<Guid, Page> _pages = [];

    private Page? Load(Person person)
    {
        try
        {
            var page = kept.ReadNote<Page>(Name, person);
            if (page is not null && IsValid(page))
            {
                return page;
            }

            kept.KeepBrokenNote(Name, person);
            logger.LogWarning("Everyfin set a broken simple home page aside");
            return Page.Empty;
        }
        catch (Exception ex) when (ex is FileNotFoundException or DirectoryNotFoundException)
        {
            return Page.Empty;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            logger.LogWarning("Everyfin could not read or set aside a simple home page");
            return null;
        }
    }

    private static bool IsValid(Page page)
    {
        if (page.Places is not { Length: 6 } || page.Subtitles is not ("off" or "on" or "large")
            || page.Rev is < 0 or long.MaxValue || (page.Rev == 0 && (page.On || page.Subtitles != "off")))
        {
            return false;
        }

        // Each revision fills at most one place.
        var stamps = new HashSet<long>();
        return page.Places.All(place => place is null || (place.Stamp > 0 && place.Stamp <= page.Rev && stamps.Add(place.Stamp)
            && place.By != Guid.Empty && place.Title != Guid.Empty && place.Name is not null && place.At != default));
    }

    public Page? Read(Guid owner)
    {
        lock (_turn)
        {
            if (_pages.TryGetValue(owner, out var known))
            {
                return known;
            }

            // Cache only what could be read or safely set aside.
            if (Load(new(owner)) is not { } page)
            {
                return null;
            }

            return _pages[owner] = page;
        }
    }

    public (Page? Page, bool Changed) Change(Guid owner, Func<Page, Page?> change)
    {
        lock (_turn)
        {
            var before = Read(owner);
            if (before is null || change(before) is not { } next)
            {
                return (before, false);
            }

            if (before != next)
            {
                kept.SetNote(Name, next, new(owner));
                _pages[owner] = next;
            }

            return (next, true);
        }
    }
}
