namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>Somebody in Seerr. Without a whole number above 0 a question to it would count as one of its administrator, so there is none.</summary>
internal sealed record SeerrPerson
{
    // Administrator, whoever decides on requests, and whoever may see those of others.
    private const int SeeingOthers = 2 | 16 | 16384;

    public SeerrPerson(int number, int rights)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(number, 1);
        (Number, Rights) = (number, rights);
    }

    public int Number { get; }

    public int Rights { get; }

    public bool SeesOthers => (Rights & SeeingOthers) != 0;
}
