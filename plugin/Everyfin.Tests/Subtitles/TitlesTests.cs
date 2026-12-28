using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Audio;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.MediaInfo;
using Xunit;
using static Jellyfin.Plugin.Everyfin.Tests.Subtitles.Tracks;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class TitlesTests : IDisposable
{
    private readonly Cinema _jellyfin = new();
    private readonly Titles _sut;

    public TitlesTests() => _sut = _jellyfin.NewTitles();

    /// <summary>What Jellyfin takes nothing out of, or not from this server.</summary>
    public static TheoryData<string, Action<MediaSourceInfo>> WhatIsLeftToJellyfin => new()
    {
        { "it lies on another server", file => file.IsRemote = true },
        { "it is an address", file => file.Protocol = MediaProtocol.Http },
        { "it is a disc in a folder", file => file.VideoType = MediaBrowser.Model.Entities.VideoType.BluRay },
        { "it stands for a disc on a shelf", file => file.Type = MediaSourceType.Placeholder },
        { "it is not a file of the library", file => file.Id = "live" },
        { "it has no subtitles", file => file.MediaStreams = [] },
    };

    private DateTimeOffset Now => _jellyfin.Jellyfin.Clock.GetUtcNow();

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void What_somebody_goes_on_with_is_first_then_the_next_episodes_and_then_what_is_new()
    {
        _jellyfin.AddPerson();
        var (begun, added) = (_jellyfin.AddFilm("Begun", Words()), _jellyfin.AddFilm("New", Words()));
        var episodes = Enumerable.Range(1, 6).Select(number => _jellyfin.AddEpisode(number, Words())).ToArray();
        _jellyfin.Begun.Add(begun);
        _jellyfin.NextUp.Add(episodes[1]);
        _jellyfin.New.AddRange([begun, added]);

        Assert.Equal(["Begun", "Episode 2", "Episode 3", "Episode 4", "New"], Find());
        Assert.All(_jellyfin.Asked, asked => Assert.Equal((true, false), (asked.Recursive, asked.IsVirtualItem)));
        var asked = Assert.Single(_jellyfin.Asked, asked => asked.MinDateCreated is not null);
        Assert.Equal((true, 200), (asked.HasSubtitles, asked.Limit));
        Assert.Equal([BaseItemKind.Movie, BaseItemKind.Episode], asked.IncludeItemTypes);
        Assert.Equal(TimeSpan.FromDays(14), Now.UtcDateTime - asked.MinDateCreated);
    }

    [Theory]
    [InlineData(29, true)]
    [InlineData(31, false)]
    public void Whoever_has_not_watched_for_a_month_has_nothing_made_ready(int days, bool expected)
    {
        _jellyfin.AddPerson();
        _jellyfin.Begun.Add(_jellyfin.AddFilm("Begun", Words()));
        _jellyfin.New.Add(_jellyfin.AddFilm("New", Words()));
        _jellyfin.LastWatched = Now.AddDays(-days);

        Assert.Equal(expected ? ["Begun", "New"] : ["New"], Find());
    }

    [Fact]
    public void Whoever_was_not_here_for_a_month_is_not_even_looked_up()
    {
        _jellyfin.AddPerson().LastActivityDate = Now.UtcDateTime.AddDays(-31);

        Assert.Empty(Find());
        Assert.Single(_jellyfin.Asked);
    }

    [Fact]
    public void Whoever_has_never_watched_has_nothing_to_go_on_with()
    {
        _jellyfin.AddPerson();
        _jellyfin.Begun.Add(_jellyfin.AddFilm("Begun", Words()));
        _jellyfin.LastWatched = null;

        Assert.Empty(Find());
    }

    [Fact]
    public void An_episode_without_a_number_has_none_after_it()
    {
        _jellyfin.AddPerson();
        var special = _jellyfin.AddEpisode(1, Words());
        special.IndexNumber = null;
        _jellyfin.AddEpisode(2, Words());
        _jellyfin.NextUp.Add(special);

        Assert.Equal(["Episode 1"], Find());
    }

    [Theory]
    [MemberData(nameof(WhatIsLeftToJellyfin), DisableDiscoveryEnumeration = true)]
    public void Some_files_are_left_to_Jellyfin(string because, Action<MediaSourceInfo> change)
    {
        var film = _jellyfin.AddFilm("New", Words());
        _jellyfin.New.Add(film);
        Assert.Equal(["New"], Find());

        change(_jellyfin.GetFile(film));

        Assert.True(_sut.FindWanted(CancellationToken.None).Count == 0, because);
    }

    [Fact]
    public void Music_has_none()
    {
        _jellyfin.New.Add(new Audio { Id = Guid.NewGuid() });

        Assert.Empty(_sut.FindWanted(CancellationToken.None));
    }

    [Fact]
    public void A_file_that_is_another_one_by_now_is_not_found()
    {
        var film = _jellyfin.AddFilm("New", Words());
        _jellyfin.New.Add(film);
        var title = Assert.Single(_sut.FindWanted(CancellationToken.None));
        Assert.Same(_jellyfin.GetFile(film), _sut.FindFile(title));

        _jellyfin.GetFile(film).ETag = "second";
        Assert.Null(_sut.FindFile(title));

        _jellyfin.Items.Clear();
        Assert.Null(_sut.FindFile(title));
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(false, false)]
    public void What_somebody_may_not_see_is_not_next_for_them(bool isNamed, bool isVisible)
    {
        var kim = _jellyfin.AddPerson().Id;
        var (now, next) = (_jellyfin.AddEpisode(1, Words()), _jellyfin.AddEpisode(2, Words()));
        if (!isVisible)
        {
            _jellyfin.Hidden.Add(next);
        }

        Assert.Equal(isVisible ? [$"{next.Id:N}"] : [], FindNext(kim, now, isNamed ? next.Id : null));
    }

    // They lie in different libraries, and the server names all of them to everybody.
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void Of_several_files_only_those_count_that_they_may_see(bool isNamed)
    {
        var kim = _jellyfin.AddPerson().Id;
        var (now, next) = (_jellyfin.AddEpisode(1, Words()), _jellyfin.AddEpisode(2, Words()));
        var (other, secret) = (_jellyfin.AddVersion(next, Words()), _jellyfin.AddVersion(next, Words()));
        _jellyfin.Hidden.Add(secret);

        Assert.Equal([$"{next.Id:N}", $"{other.Id:N}"], FindNext(kim, now, isNamed ? next.Id : null));
    }

    // Such as a script with a key, which is nobody. Jellyfin throws when it is asked for no one.
    [Fact]
    public void For_nobody_nothing_is_next()
    {
        var (now, next) = (_jellyfin.AddEpisode(1, Words()), _jellyfin.AddEpisode(2, Words()));

        Assert.Empty(FindNext(Guid.Empty, now, next.Id));
    }

    [Fact]
    public void Looking_ends_when_the_moment_is_over() =>
        Assert.Throws<OperationCanceledException>(() =>
        {
            _jellyfin.AddPerson();
            _sut.FindWanted(new(canceled: true));
        });

    private string[] FindNext(Guid person, BaseItem now, Guid? named) => [.. _sut.FindNext(new(person, now.Id, named, true)).Select(title => title.Id)];

    private string[] Find() => [.. _sut.FindWanted(CancellationToken.None).Select(title => _jellyfin.Items.Single(item => item.Id == title.Item).Name)];
}
