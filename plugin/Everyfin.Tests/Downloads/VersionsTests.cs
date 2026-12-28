using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.MediaInfo;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

public sealed class VersionsTests : IDisposable
{
    private readonly Studio _jellyfin = new();

    public static TheoryData<string, MediaSourceInfo> WhatIsLeftToJellyfin
    {
        get
        {
            static MediaSourceInfo New(Action<MediaSourceInfo> change)
            {
                var file = new MediaSourceInfo { Protocol = MediaProtocol.File, RunTimeTicks = 1, MediaStreams = [new() { Type = MediaStreamType.Video, Width = 1, Height = 1 }] };
                change(file);
                return file;
            }

            return new()
            {
                { "on another server", New(file => file.IsRemote = true) },
                { "an address", New(file => file.Protocol = MediaProtocol.Http) },
                { "a disc", New(file => file.VideoType = VideoType.BluRay) },
                { "nobody knows how long", New(file => file.RunTimeTicks = null) },
                { "without a picture", New(file => file.MediaStreams = []) },
                { "nobody knows how large", New(file => file.MediaStreams = [new() { Type = MediaStreamType.Video }]) },
            };
        }
    }

    public void Dispose() => _jellyfin.Dispose();

    [Theory]
    [InlineData(PermissionKind.EnableContentDownloading)]
    [InlineData(PermissionKind.EnablePlaybackRemuxing)]
    [InlineData(PermissionKind.EnableVideoPlaybackTranscoding)]
    public void Somebody_needs_each_right_that_an_app_asks_for(PermissionKind right)
    {
        var (sut, person, recipe) = (_jellyfin.NewVersions(), _jellyfin.AddPerson(), _jellyfin.Plan(_jellyfin.AddFilm()));
        Assert.Equal((true, null), (sut.MayConvert(person.Id), sut.Refuse(person.Id, recipe)));

        _jellyfin.Allow(person, false, right);

        Assert.Equal((false, State.NotForYou), (sut.MayConvert(person.Id), sut.Refuse(person.Id, recipe)));
    }

    // What is on a phone is watched without the server.
    [Fact]
    public void Whoever_has_a_limit_of_time_has_no_downloads()
    {
        var (sut, person, recipe) = (_jellyfin.NewVersions(), _jellyfin.AddPerson(), _jellyfin.Plan(_jellyfin.AddFilm()));

        _jellyfin.Watching.Counted = new HashSet<Guid> { person.Id };

        Assert.Equal((false, State.NotForYou), (sut.MayConvert(person.Id), sut.Refuse(person.Id, recipe)));
        Assert.Null(sut.Refuse(_jellyfin.AddPerson().Id, recipe));
    }

    [Fact]
    public void Whoever_is_shut_out_or_gone_may_have_nothing()
    {
        var (sut, person, recipe) = (_jellyfin.NewVersions(), _jellyfin.AddPerson(), _jellyfin.Plan(_jellyfin.AddFilm()));
        _jellyfin.Allow(person, true, PermissionKind.IsDisabled);

        Assert.Equal((State.NotForYou, State.NotForYou), (sut.Refuse(person.Id, recipe), sut.Refuse(Guid.NewGuid(), recipe)));
    }

    [Theory]
    [InlineData("aac", null)]
    [InlineData("mp3", State.NotForYou)]
    public void The_right_to_convert_sound_is_for_sound_that_changes(string plays, string? expected)
    {
        var (person, film) = (_jellyfin.AddPerson(PermissionKind.EnableAudioPlaybackTranscoding), _jellyfin.AddFilm());

        Assert.Equal(expected, _jellyfin.NewVersions().Refuse(person.Id, _jellyfin.Plan(film, wish => wish with { SoundCodecs = [plays] })));
    }

    [Fact]
    public void What_is_not_there_and_what_is_not_for_them_is_the_same()
    {
        var (sut, person, film) = (_jellyfin.NewVersions(), _jellyfin.AddPerson(), _jellyfin.AddFilm());
        var recipe = _jellyfin.Plan(film);
        film.HiddenFrom.Add(person.Id);
        Assert.Equal((State.Gone, State.Gone), (sut.Refuse(person.Id, recipe), sut.RefuseSource(person.Id, film.Id)));
        Assert.Equal(State.Gone, sut.RefuseSource(person.Id, Guid.Empty));

        film.HiddenFrom.Clear();
        _jellyfin.Films.Clear();

        Assert.Equal(State.Gone, sut.Refuse(person.Id, recipe));
        Assert.Null(sut.Find(film.Id));
    }

    [Fact]
    public void Another_file_in_its_place_is_noticed()
    {
        var (sut, person, film) = (_jellyfin.NewVersions(), _jellyfin.AddPerson(), _jellyfin.AddFilm());
        var recipe = _jellyfin.Plan(film);
        Assert.Equal((true, false), (sut.IsThere(recipe), sut.IsUnseen(film.Id)));

        film.Replace();
        Assert.Equal((true, true), (sut.IsThere(recipe), sut.IsUnseen(film.Id)));
        film.Scan();

        Assert.Equal((false, false, State.Changed), (sut.IsThere(recipe), sut.IsUnseen(film.Id), sut.Refuse(person.Id, recipe)));
    }

    [Theory]
    [MemberData(nameof(WhatIsLeftToJellyfin))]
    public void Not_every_title_can_be_made_beforehand(string what, MediaSourceInfo file)
    {
        var id = Guid.NewGuid();
        file.Id = id.ToString("N");
        _jellyfin.Films.Add(new() { Id = id, File = file });

        Assert.True(_jellyfin.NewVersions().Find(id) is null, what);
    }
}
