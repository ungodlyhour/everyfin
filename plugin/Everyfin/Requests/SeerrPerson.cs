namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>Somebody in Seerr. Without a whole number above 0 a question to it would count as one of its administrator, so there is none.</summary>
internal sealed record SeerrPerson
{
    // Administrator, and whoever decides on requests.
    private const int Deciding = 2 | 16;

    // And whoever may see those of others.
    private const int SeeingOthers = Deciding | 16384;

    public SeerrPerson(int number, int rights)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(number, 1);
        (Number, Rights) = (number, rights);
    }

    public int Number { get; }

    public int Rights { get; }

    public SeerrAccount? Account { get; init; }

    public bool IsMatched => Account is not null;

    public bool Movie4k { get; init; }

    public bool Series4k { get; init; }

    public bool Decides => (Rights & Deciding) != 0;

    public bool SeesOthers => (Rights & SeeingOthers) != 0;
}
