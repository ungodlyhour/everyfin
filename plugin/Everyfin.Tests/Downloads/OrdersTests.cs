using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;
using Xunit;
using Film = Jellyfin.Plugin.Everyfin.Downloads.Film;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

public sealed class OrdersTests : IDisposable
{
    private readonly Studio _jellyfin = new();

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void Two_who_want_the_same_get_the_same_film_and_hear_nothing_of_each_other()
    {
        var (kim, ben, film) = (_jellyfin.AddPerson(), _jellyfin.AddPerson(), _jellyfin.AddFilm());

        var (first, second) = (_jellyfin.Orders.Add(kim, "phone", _jellyfin.Plan(film))!, _jellyfin.Orders.Add(ben, "phone", _jellyfin.Plan(film))!);

        Assert.Equal(first.Film.Id, second.Film.Id);
        Assert.NotEqual(first.Order.Id, second.Order.Id);
        Assert.Equal((first.Order, second.Order), (Assert.Single(_jellyfin.Orders.GetOf(kim, "phone")).Order, Assert.Single(_jellyfin.Orders.GetOf(ben, "phone")).Order));
    }

    [Fact]
    public void Another_file_sound_or_quality_is_another_film()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        Func<Wish, Wish>[] changes = [wish => wish, wish => wish with { Bitrate = 3_000_000 }, wish => wish with { Width = 640 }, wish => wish with { Codec = "av1" }, wish => wish with { SoundCodecs = [] }];

        Assert.All(changes, change => _jellyfin.Orders.Add(kim, "phone", _jellyfin.Plan(film, change)));
        film.Replace();
        film.Scan();
        _jellyfin.Order(kim, film);

        Assert.Equal(changes.Length + 1, _jellyfin.Orders.Films.Count);
    }

    // The answer to the first try may never have arrived.
    [Fact]
    public void A_device_that_orders_twice_has_one_order_and_two_devices_have_two()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());

        string[] devices = ["phone", "phone", "tablet"];

        var orders = devices.Select(device => _jellyfin.Orders.Add(kim, device, _jellyfin.Plan(film))!.Order.Id).ToArray();

        Assert.Equal((orders[0], 2), (orders[1], orders.Distinct().Count()));
        _jellyfin.Orders.Remove(kim, "phone", orders[2]);
        Assert.Single(_jellyfin.Orders.GetOf(kim, "tablet"));
        _jellyfin.Orders.Remove(kim, "phone", orders[0]);
        Assert.Single(_jellyfin.Orders.Films);
        _jellyfin.Orders.Remove(kim, "tablet", orders[2]);
        Assert.Empty(_jellyfin.Orders.Films);
    }

    [Fact]
    public void People_take_turns_and_what_was_begun_goes_on()
    {
        var (kim, ben) = (_jellyfin.AddPerson(), _jellyfin.AddPerson());
        var films = Enumerable.Range(0, 5).Select(_ => _jellyfin.AddFilm()).ToArray();
        var series = films[..3].Select(film => OrderLater(kim, film)).ToArray();
        var others = films[2..].Select(film => OrderLater(ben, film)).ToArray();
        Assert.Equal(series[2].Id, others[0].Id);
        string[] turns = [series[0].Id, others[0].Id, series[1].Id, others[1].Id, others[2].Id];
        Assert.Equal(turns, List());

        // Kim has had one, so it is the turn of Ben.
        _jellyfin.Orders.SetMade(series[0], 1);
        Assert.Equal([others[0].Id, series[1].Id, others[1].Id, others[2].Id], List());

        _jellyfin.Orders.Change(others[2].Id, film => film with { Folder = "begun" });
        Assert.Equal([others[2].Id, others[0].Id], List()[..2]);
        _jellyfin.Orders.Change(others[2].Id, film => film with { HasFailed = true });
        Assert.Equal([others[0].Id, series[1].Id, others[1].Id], List());

        string[] List() => [.. _jellyfin.Orders.GetTurns().Select(film => film.Id)];
    }

    [Fact]
    public void All_of_it_is_there_after_a_restart()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        var ordered = _jellyfin.Orders.Add(kim, "phone", _jellyfin.Plan(film))!;
        _jellyfin.Orders.SetPace(7);
        _jellyfin.Orders.SetMade(ordered.Film, 5);

        var sut = _jellyfin.NewOrders();

        Assert.Equal((ordered.Order, 7), (Assert.Single(sut.GetOf(kim, "phone")).Order, sut.Pace));
        Assert.Equal(ordered.Film with { MadeAt = _jellyfin.Jellyfin.Clock.GetUtcNow(), Size = 5 }, Assert.Single(sut.Films));
    }

    // Jellyfin has just started and has not read its accounts yet.
    [Fact]
    public void Nothing_is_forgotten_while_nobody_seems_to_be_there()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        _jellyfin.Order(kim, film);
        var user = _jellyfin.People[kim.Id];
        var sut = _jellyfin.NewOrders();

        _jellyfin.People.Clear();
        sut.Tidy();
        Assert.Single(sut.Films);
        _jellyfin.People.Add(kim.Id, user);
        sut.Tidy();

        Assert.Single(sut.GetTurns());
    }

    [Fact]
    public void What_somebody_has_ordered_goes_with_them()
    {
        var (kim, ben) = (_jellyfin.AddPerson(), _jellyfin.AddPerson());
        _jellyfin.Order(kim, _jellyfin.AddFilm());
        var left = _jellyfin.Order(ben, _jellyfin.AddFilm());

        _jellyfin.People.Remove(kim.Id);
        _jellyfin.Orders.Tidy();

        Assert.Equal(left.Id, Assert.Single(_jellyfin.Orders.Films).Id);
    }

    [Fact]
    public void A_film_waits_two_weeks_for_its_device_and_an_order_a_month_for_its_film()
    {
        var kim = _jellyfin.AddPerson();
        var (made, never) = (_jellyfin.AddFilm(), _jellyfin.AddFilm());
        var film = _jellyfin.Order(kim, made);
        _jellyfin.Order(kim, never);
        Pass(10);
        _jellyfin.Orders.SetMade(film, 1);

        Pass(14);
        Assert.Equal(2, _jellyfin.Orders.Films.Count);
        // Another device wants it, too.
        _jellyfin.Order(kim, made, "tablet");
        Pass(1);
        Assert.Equal((0, 1), (_jellyfin.Orders.GetOf(kim, "phone").Count(ordered => ordered.Film.Id == film.Id), _jellyfin.Orders.GetOf(kim, "tablet").Count));
        Pass(5);
        Assert.Equal(2, _jellyfin.Orders.Films.Count);
        Pass(1);

        Assert.Equal(film.Id, Assert.Single(_jellyfin.Orders.Films).Id);

        void Pass(int days)
        {
            _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromDays(days));
            _jellyfin.Orders.Tidy();
        }
    }

    [Fact]
    public async Task Whoever_orders_while_the_pace_is_noted_loses_nothing()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        var recipes = Enumerable.Range(1, 100).Select(more => _jellyfin.Plan(film, wish => wish with { Bitrate = 3_000_000 + (more * 1000) })).ToArray();

        var pace = Task.Run(() => Assert.All(recipes, _ => _jellyfin.Orders.SetPace(1)), TestContext.Current.CancellationToken);
        Assert.All(recipes, recipe => _jellyfin.Orders.Add(kim, "phone", recipe));
        await pace;

        Assert.Equal(recipes.Length, _jellyfin.Orders.Films.Count);
    }

    [Fact]
    public void Nobody_orders_without_an_end()
    {
        var (kim, film) = (_jellyfin.AddPerson(), _jellyfin.AddFilm());
        var recipe = _jellyfin.Plan(film);
        for (var at = 0; at < Orders.Most; at++)
        {
            Assert.NotNull(_jellyfin.Orders.Add(kim, $"{at}", recipe));
        }

        Assert.Null(_jellyfin.Orders.Add(kim, "one more", recipe));
        Assert.NotNull(_jellyfin.Orders.Add(kim, "7", recipe));
    }

    private Film OrderLater(Person person, PretendedFilm film)
    {
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(1));
        return _jellyfin.Order(person, film);
    }
}
