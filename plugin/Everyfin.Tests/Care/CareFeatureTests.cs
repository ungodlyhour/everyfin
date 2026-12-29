using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Care;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Care;

public sealed class CareFeatureTests : IAsyncLifetime
{
    private const string Api = "/everyfin/api/care/1";
    private const string People = Api + "/people";
    private const string Settings = "/everyfin/api/settings";
    private const string Admin = "administrator";
    private const string Kim = "7a1d3c526f0e4b7b9d5e0c1f2a3b4c5d";
    private const string Rose = "0f9e8d7c6b5a49382716051423324150";

    private readonly WebServer _sut = new([typeof(CareFeature)]);

    public CareFeatureTests()
    {
        _sut.AddAccount("Rose", user => user.Id = Guid.Parse(Rose));
        _sut.AddAccount("Kim", user => user.Id = Guid.Parse(Kim));
    }

    public ValueTask InitializeAsync() => _sut.InitializeAsync();

    public ValueTask DisposeAsync() => _sut.DisposeAsync();

    [Fact]
    public async Task Each_side_hears_just_what_the_examples_say()
    {
        Check("about/without-care", await About(Kim));
        Check("care/neither", await Me(Kim));
        var (status, saved) = await _sut.AskAs(Admin, $"{People}/{Rose}", HttpMethod.Put, Example("care/set"));

        Assert.Equal(HttpStatusCode.OK, status);
        var expected = Example("care/people");
        Assert.True(JsonNode.DeepEquals(expected["people"]![1], saved));
        Check("care/people", (await _sut.AskAs(Admin, People)).Says!);
        Check("care/people", (await _sut.AskAs(Admin, Settings)).Says!["features"]!["care"]!["settings"]!);
        Check("about/with-care", await About(Kim));
        Check("about/with-helpers", await About(Rose));
        Check("care/me", await Me(Kim));
        Check("care/helpers", await Me(Rose));
        Check("care/person", (await Find(Kim, Rose)).Says!);
    }

    [Fact]
    public async Task Only_an_administrator_can_name_helpers_or_see_the_choices_even_for_somebody_they_look_after()
    {
        await Set(Rose, [Kim]);
        foreach (var who in new[] { Kim, Rose, _sut.AddAccount("Tom") })
        {
            Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs(who, People));
            Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs(who, Settings));
            Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs(who, $"{Settings}/care", HttpMethod.Post, new { }));
            foreach (var id in new[] { Rose, Guid.NewGuid().ToString("N") })
            {
                Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs(who, $"{People}/{id}", HttpMethod.Put, new { helpers = Array.Empty<string>(), rev = Kim }));
            }
        }

        Check("care/me", await Me(Kim));
    }

    [Fact]
    public async Task Somebody_else_cannot_tell_whether_either_account_exists()
    {
        var tom = _sut.AddAccount("Tom");
        await Set(Rose, [Kim]);

        Check("about/without-care", await About(tom));
        Check("care/neither", (await _sut.AskAs(tom, $"{Api}/me?person={Kim}&userId={Rose}")).Says!);
        foreach (var id in new[] { Rose, Kim, tom, Guid.NewGuid().ToString("N"), Guid.Empty.ToString("N"), "nobody" })
        {
            Assert.Equal((HttpStatusCode.NotFound, null), await Find(tom, id));
        }

        Assert.Equal((HttpStatusCode.NotFound, null), await Find(Rose, Kim));
        Assert.Equal((HttpStatusCode.NotFound, null), await Find(Kim, tom));
    }

    [Fact]
    public async Task A_key_can_set_the_choices_but_gets_no_personal_answer_and_a_stranger_gets_nothing()
    {
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("key", People)).Status);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("key", $"{People}/{Rose}", HttpMethod.Put, Example("care/set"))).Status);
        foreach (var path in new[] { $"{Api}/me", $"{People}/{Rose}" })
        {
            Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs("key", path));
            using var answer = await _sut.Ask(path);
            Assert.Equal(HttpStatusCode.Unauthorized, answer.StatusCode);
        }

        using var put = await _sut.Ask($"{People}/{Rose}", method: HttpMethod.Put, content: Example("care/set"));
        Assert.Equal(HttpStatusCode.Unauthorized, put.StatusCode);
    }

    [Fact]
    public async Task An_administrator_alone_has_nobody_to_look_after()
    {
        _sut.Accounts[Guid.Parse(Kim)].SetPermission(PermissionKind.IsAdministrator, true);
        _sut.Accounts.Remove(Guid.Parse(Rose));
        _sut.People.Remove(Guid.Parse(Rose));
        var offer = await About(Kim);
        Assert.False((bool)offer["looksAfter"]!);
        Assert.False((bool)offer["on"]!);
    }

    [Fact]
    public async Task Administrators_can_look_after_everybody_while_they_are_administrators()
    {
        var kim = _sut.Accounts[Guid.Parse(Kim)];
        kim.SetPermission(PermissionKind.IsAdministrator, true);
        Check("about/with-care-for-all", await About(Kim));
        Check("care/me", await Me(Kim));
        Check("care/person", (await Find(Kim, Rose)).Says!);
        Check("care/neither", await Me(Rose));
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Guid.NewGuid().ToString("N"))).Status);

        kim.SetPermission(PermissionKind.IsAdministrator, false);
        Check("about/without-care", await About(Kim));
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
    }

    [Fact]
    public async Task Even_an_administrator_needs_two_enabled_accounts()
    {
        var kim = _sut.Accounts[Guid.Parse(Kim)];
        var rose = _sut.Accounts[Guid.Parse(Rose)];
        kim.SetPermission(PermissionKind.IsAdministrator, true);
        rose.SetPermission(PermissionKind.IsDisabled, true);
        Check("care/neither", await Me(Kim));
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        rose.SetPermission(PermissionKind.IsDisabled, false);
        kim.SetPermission(PermissionKind.IsDisabled, true);
        Check("about/without-care", await About(Kim));
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
    }

    [Fact]
    public async Task Somebody_can_help_several_people_and_have_help_themselves_without_passing_any_rights_on()
    {
        var tom = _sut.AddAccount("Tom");
        var jo = _sut.AddAccount("Jo");
        await Set(Rose, [tom, Kim]);
        await Set(tom, [Kim]);
        await Set(Kim, [jo]);

        Assert.Equal("""{"on":true,"administrator":false,"looksAfter":true,"hasHelpers":true,"v":[1]}""", (await About(Kim)).ToJsonString());
        Assert.Equal($$"""{"people":[{"id":"{{Rose}}","name":"Rose"},{"id":"{{tom}}","name":"Tom"}],"helpers":["Jo"]}""", (await Me(Kim)).ToJsonString());
        Assert.Equal("""{"people":[],"helpers":["Kim","Tom"]}""", (await Me(Rose)).ToJsonString());
        Assert.Equal(HttpStatusCode.NotFound, (await Find(jo, Rose)).Status);

        var rev = (string)(await Account(Rose))["rev"]!;
        await Set(Rose, [tom], rev);
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Find(tom, Rose)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Find(Kim, tom)).Status);
    }

    [Fact]
    public async Task Taking_somebody_off_counts_from_the_next_question_on_both_sides()
    {
        await Set(Rose, [Kim]);
        Assert.Equal(HttpStatusCode.OK, (await Find(Kim, Rose)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Set(Rose, [], "1")).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        foreach (var id in new[] { Rose, Kim })
        {
            Check("about/without-care", await About(id));
            Check("care/neither", await Me(id));
        }
    }

    [Theory]
    [InlineData(Kim, Rose)]
    [InlineData(Rose, Kim)]
    public async Task Either_account_being_disabled_stops_it_and_an_administrator_can_still_take_the_choice_off(string id, string other)
    {
        await Set(Rose, [Kim]);
        var user = _sut.Accounts[Guid.Parse(id)];
        user.SetPermission(PermissionKind.IsDisabled, true);

        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(id, $"{Api}/me")).Status);
        Check("about/without-care", await About(id));
        Check("about/without-care", await About(other));
        Check("care/neither", await Me(other));
        Assert.True((bool)(await Account(id))["disabled"]!);
        user.SetPermission(PermissionKind.IsDisabled, false);
        Assert.Equal(HttpStatusCode.OK, (await Find(Kim, Rose)).Status);
        user.SetPermission(PermissionKind.IsDisabled, true);
        Assert.Equal(HttpStatusCode.OK, (await Set(Rose, [], "1")).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await Set(Rose, [Kim], "2")).Status);

        user.SetPermission(PermissionKind.IsDisabled, false);
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
    }

    [Theory]
    [InlineData(Kim, Rose)]
    [InlineData(Rose, Kim)]
    public async Task A_new_account_with_the_same_name_inherits_nothing(string id, string other)
    {
        await Set(Rose, [Kim]);
        var user = _sut.Accounts[Guid.Parse(id)];
        user.Username = "Pat";
        Assert.Contains("Pat", (await Me(other)).ToJsonString(), StringComparison.Ordinal);
        _sut.Accounts.Remove(user.Id);
        _sut.People.Remove(user.Id);
        var again = _sut.AddAccount("Pat");

        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await Find(id == Kim ? again : Kim, id == Rose ? again : Rose)).Status);
        Check("care/neither", await Me(again));
        Check("care/neither", await Me(other));
        Assert.DoesNotContain(id, (await _sut.AskAs(Admin, People)).Says!.ToJsonString(), StringComparison.Ordinal);
        Assert.Equal(HttpStatusCode.NotFound, (await Set(Rose, [Kim], "2")).Status);
        Assert.Equal(HttpStatusCode.OK, (await Set(again, [other])).Status);
        Assert.DoesNotContain(user.Id.ToString(), File.ReadAllText(_sut.At("config/everyfin.json")), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("""{"helpers":[]}""")]
    [InlineData("""{"rev":"","helpers":null}""")]
    [InlineData("""{"rev":"","helpers":["Kim"]}""")]
    [InlineData("""{"rev":"","helpers":[null]}""")]
    [InlineData("""{"rev":"","helpers":["0f9e8d7c-6b5a-4938-2716-051423324150"]}""")]
    [InlineData("""{"rev":"","helpers":["7a1d3c526f0e4b7b9d5e0c1f2a3b4c5d","7a1d3c526f0e4b7b9d5e0c1f2a3b4c5d"]}""")]
    public async Task A_choice_must_be_clear_and_never_include_the_person_themselves(string content)
    {
        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(Admin, $"{People}/{Rose}", HttpMethod.Put, JsonNode.Parse(content))).Status);
        Check("care/neither", await Me(Rose));
    }

    [Fact]
    public async Task Returning_to_no_helpers_does_not_make_an_old_tab_current_even_after_a_restart()
    {
        var added = (await Set(Rose, [Kim])).Says!;
        await Set(Rose, [], (string)added["rev"]!);
        Assert.Equal(HttpStatusCode.Conflict, (await Set(Rose, [Kim])).Status);
        Assert.Equal("", (string?)(await Account(Kim))["rev"]);
        var users = _sut.Services.GetRequiredService<IUserManager>();
        var later = new HomeCare(new Kept(_sut.Paths), new People(users), users);
        Assert.Equal("2", later.Accounts().Single(one => one.Id == Rose).Rev);
        Assert.Equal(Problem.Changed, later.Change(new() { [Rose] = new("", [Kim]) }).Problem);
        Assert.Equal("3", later.Change(new() { [Rose] = new("2", [Kim]) }).Saved!.Rev);
    }

    [Fact]
    public void A_choice_saved_before_counters_keeps_its_revision_until_the_first_change()
    {
        var kept = new Kept(_sut.Paths);
        kept.SetSettings("care", new { people = new Dictionary<Guid, Guid[]> { [Guid.Parse(Rose)] = [Guid.Parse(Kim)] } });
        var users = _sut.Services.GetRequiredService<IUserManager>();
        var care = new HomeCare(kept, new People(users), users);
        Assert.Equal(Kim, care.Accounts().Single(one => one.Id == Rose).Rev);
        Assert.Equal("1", care.Change(new() { [Rose] = new(Kim, []) }).Saved!.Rev);
    }

    [Fact]
    public async Task An_old_copy_cannot_give_somebody_back_the_right_to_look_after_a_page()
    {
        var tom = _sut.AddAccount("Tom");
        await Set(Rose, [Kim]);
        await Set(Rose, [], "1");
        Assert.Equal(HttpStatusCode.Conflict, (await Set(Rose, [Kim, tom], "1")).Status);
        Assert.Equal("Somebody else has changed who looks after a home page. Load this page again.",
            await Save(new() { [Kim] = new("", [tom]), [Rose] = new("1", [Kim, tom]) }));
        Check("care/neither", await Me(Kim));
        Check("care/neither", await Me(Rose));
    }

    [Fact]
    public async Task The_page_saves_every_changed_person_together_and_leaves_the_rest_alone()
    {
        var tom = _sut.AddAccount("Tom");
        await Set(tom, [Rose]);

        Assert.Null(await Save(new() { [Rose] = new("", [Kim, tom]), [Kim] = new("", [Rose]) }));
        Assert.Null(await Save([]));
        Assert.Equal(HttpStatusCode.OK, (await Find(Rose, tom)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Find(Rose, Kim)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Find(tom, Rose)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Find(Kim, Rose)).Status);
        Assert.NotNull((await _sut.AskAs(Admin, $"{Settings}/care", HttpMethod.Post, new { })).Says!["problem"]);
        Assert.NotNull(await Save(new() { [tom] = new(Rose, [tom]) }));
        Assert.NotNull(await Save(new() { [Guid.NewGuid().ToString("N")] = new("", [Rose]) }));
        Assert.Equal(HttpStatusCode.OK, (await Find(Rose, tom)).Status);
    }

    [Fact]
    public async Task Only_account_ids_are_kept_after_a_restart_and_deleting_everything_ends_access()
    {
        await Set(Rose, [Kim]);
        var file = _sut.At("config/everyfin.json");
        var settings = File.ReadAllText(file);
        Assert.DoesNotContain("Rose", settings, StringComparison.Ordinal);
        Assert.DoesNotContain("Kim", settings, StringComparison.Ordinal);
        var users = _sut.Services.GetRequiredService<IUserManager>();
        var later = new HomeCare(new Kept(_sut.Paths), new People(users), users);
        Assert.True(later.MayLookAfter(Guid.Parse(Kim), Guid.Parse(Rose)));
        later.Close();
        Assert.False(later.MayLookAfter(Guid.Parse(Kim), Guid.Parse(Rose)));
        Assert.Equal(Problem.Gone, later.Change(new() { [Rose] = new(Kim, []) }).Problem);

        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(Admin, Settings, HttpMethod.Delete)).Status);
        Assert.False(File.Exists(file));
        Assert.Equal(HttpStatusCode.NotFound, (await Find(Kim, Rose)).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await Set(Rose, [Kim])).Status);
        Assert.False((bool)(await About(Kim))["on"]!);
    }

    private static JsonNode Example(string name) =>
        JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", $"{name}.json")))!;

    private static void Check(string name, JsonNode answer)
    {
        var example = Example(name);
        Assert.True(JsonNode.DeepEquals(example["features"]?["care"] ?? example, answer), $"{name}: {answer}");
    }

    private async Task<JsonNode> About(string who) =>
        (await _sut.AskAs(who, "/everyfin/api/about")).Says!["features"]!["care"]!;

    private async Task<JsonNode> Me(string who) => (await _sut.AskAs(who, $"{Api}/me")).Says!;

    private async Task<JsonNode> Account(string id) =>
        (await _sut.AskAs(Admin, People)).Says!["people"]!.AsArray().Single(one => (string)one!["id"]! == id)!;

    private Task<(HttpStatusCode Status, JsonNode? Says)> Find(string who, string id) => _sut.AskAs(who, $"{People}/{id}");

    private Task<(HttpStatusCode Status, JsonNode? Says)> Set(string id, string[] helpers, string rev = "") =>
        _sut.AskAs(Admin, $"{People}/{id}", HttpMethod.Put, new { helpers, rev });

    private async Task<string?> Save(Dictionary<string, Choice> people) =>
        (string?)(await _sut.AskAs(Admin, $"{Settings}/care", HttpMethod.Post, new { people })).Says!["problem"];
}
