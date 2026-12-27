using System.Reflection;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using Jellyfin.Plugin.Everyfin.Echo;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common.Plugins;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Plugins;
using MediaBrowser.Controller.Providers;
using MediaBrowser.Model.Plugins;
using MediaBrowser.Model.Tasks;
using Microsoft.AspNetCore.Mvc;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

/// <summary>
/// What no guard could help against, because it turns off the whole plugin or ends the server. "The rules" in docs/plugin.md say how to do
/// without.
/// </summary>
public sealed partial class RulesTests
{
    private const BindingFlags Declared =
        BindingFlags.DeclaredOnly | BindingFlags.Instance | BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic;

    private static readonly Type[] WhatEveryPluginHas = [typeof(BasePlugin), typeof(IHasWebPages), typeof(IPluginServiceRegistrator)];

    // Where .NET lies. What comes from elsewhere is Jellyfin's, or comes with it.
    private static readonly string[] Dotnet = [Path.GetDirectoryName(typeof(object).Assembly.Location)!, Path.GetDirectoryName(typeof(ControllerBase).Assembly.Location)!];

    public static TheoryData<Type> WhatHoldsJellyfin => [
        typeof(Implements), typeof(Derives), typeof(Holds), typeof(MayHold), typeof(Remembers), typeof(HoldsPair), typeof(Awaits), typeof(GoesThrough), typeof(Captures),
    ];

    public static TheoryData<Type> WhatOnlyPointsToJellyfin => [typeof(PointsTo), typeof(AwaitsWithThen), typeof(EchoFeature)];

    private static Type[] All => typeof(Plugin).Assembly.GetTypes();

    // Jellyfin loads every type of a plugin at once, and turns the plugin off when one of them does not work.
    [Fact]
    public void No_type_holds_what_Jellyfin_may_lack() => Assert.Equal([], All.SelectMany(FindWhatItHolds));

    [Theory]
    [MemberData(nameof(WhatHoldsJellyfin))]
    public void Holding_it_is_found(Type sample) => Assert.NotEmpty(WithHidden(sample).SelectMany(FindWhatItHolds));

    [Theory]
    [MemberData(nameof(WhatOnlyPointsToJellyfin))]
    public void Pointing_to_it_is_fine(Type sample) => Assert.Equal([], WithHidden(sample).SelectMany(FindWhatItHolds));

    // What such a method throws reaches nobody, and .NET ends the server.
    [Fact]
    public void Nothing_is_async_and_void()
    {
        Assert.Equal([], All.SelectMany(FindAsyncVoid));
        Assert.Equal([nameof(NobodyWaits.Go)], FindAsyncVoid(typeof(NobodyWaits)));
    }

    // One that names a missing part of Jellyfin in a method ends the server at its start.
    [Fact]
    public void Only_the_frame_and_the_web_app_have_controllers() =>
        Assert.Equal([typeof(ApiController), typeof(WebController)], All.Where(type => type.IsAssignableTo(typeof(ControllerBase))).OrderBy(type => type.Name));

    [Fact]
    public void Every_feature_has_a_folder_and_a_name_of_its_own()
    {
        var features = Features.FindAll(typeof(Plugin).Assembly).Concat(Features.FindAll(typeof(EchoFeature).Assembly)).ToArray();
        var names = features.Select(type => type.GetCustomAttribute<FeatureAttribute>()!.Name).ToArray();

        Assert.All(features, type => Assert.True(type.IsAssignableTo(typeof(Feature)) && type.IsSealed, type.FullName));
        Assert.Equal(features.Length, features.Select(type => type.Namespace).Except([typeof(Plugin).Namespace, typeof(Feature).Namespace]).Count());
        Assert.Equal(names.Length, names.Except(["about", "settings"]).Count());
        Assert.All(names, name => Assert.Matches(NameInAnAddress(), name));
        Assert.All(features, type => Assert.NotEmpty(type.GetCustomAttribute<FeatureAttribute>()!.Versions));
    }

    private static IEnumerable<string> FindWhatItHolds(Type type)
    {
        var inherited = type.BaseType?.GetInterfaces() ?? [];
        var built = type.GetInterfaces().Except(inherited).Append(type.BaseType).OfType<Type>().Except(WhatEveryPluginHas).Where(IsBuiltOnJellyfin);
        var fields = type.GetFields(Declared).Where(field => field.FieldType.IsValueType && !field.IsLiteral && IsBuiltOnJellyfin(field.FieldType));
        return built.Select(one => $"{type} is a {one}").Concat(fields.Select(field => $"{type} has {field}"));
    }

    private static bool IsBuiltOnJellyfin(Type type) =>
        (!type.IsGenericParameter && type.Assembly != typeof(Plugin).Assembly && type.Assembly != typeof(RulesTests).Assembly
            && !Dotnet.Contains(Path.GetDirectoryName(type.Assembly.Location)))
        || type.GetGenericArguments().Any(IsBuiltOnJellyfin);

    private static IEnumerable<string> FindAsyncVoid(Type type) =>
        type.GetMethods(Declared).Where(method => method.ReturnType == typeof(void) && method.IsDefined(typeof(AsyncStateMachineAttribute))).Select(method => method.Name);

    // The compiler makes classes of its own for what waits and for what is remembered.
    private static IEnumerable<Type> WithHidden(Type type) => type.GetNestedTypes(Declared).SelectMany(WithHidden).Prepend(type);

    [GeneratedRegex("^[a-z]+(-[a-z]+)*$")]
    private static partial Regex NameInAnAddress();

#pragma warning disable CA1812, CS0649, CS0169, CA1823
    private sealed class Implements : IHasOrder
    {
        public int Order => 0;
    }

    private sealed class Derives : Comparer<BaseItem>
    {
        public override int Compare(BaseItem? x, BaseItem? y) => 0;
    }

    private sealed class Holds
    {
        private TaskState _state;
    }

    private sealed class MayHold
    {
        private TaskState? _state;
    }

    private static class Remembers
    {
        private static TaskState _state;
    }

    private sealed class HoldsPair
    {
        private KeyValuePair<string, BaseItem> _pair;
    }

    private sealed class Awaits
    {
        public static async Task<string> Go(Task<BaseItem> film) => (await film).Name;
    }

    private sealed class GoesThrough
    {
        public static async Task Go(List<BaseItem> films)
        {
            foreach (var film in films)
            {
                await Task.Delay(film.Name.Length);
            }
        }
    }

    private sealed class Captures
    {
        public static Func<string> Go(TaskState state) => () => state.ToString();
    }

    private sealed class NobodyWaits
    {
        public static async void Go() => await Task.Yield();
    }

    private sealed class PointsTo
    {
        private const TaskState Idle = TaskState.Idle;

        private BaseItem? _film;
        private List<TaskState>? _states;
        private Func<BaseItem, TaskState>? _find;

        public static TaskState Go(TaskState state) => state;
    }

    private sealed class AwaitsWithThen
    {
        public static async Task<string> Go(Task<BaseItem> film) => await film.Then(film => film.Name);
    }
#pragma warning restore CA1812, CS0649, CS0169, CA1823
}
