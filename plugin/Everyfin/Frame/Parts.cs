using System.Reflection;
using System.Runtime.CompilerServices;
using Microsoft.Extensions.DependencyInjection;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// What a constructor of ours is given: a class of this plugin, made once and the same for every feature, the time, and else what Jellyfin
/// has.
/// </summary>
internal sealed class Parts(IServiceProvider jellyfin, TimeProvider clock) : IServiceProvider
{
    private const BindingFlags Declared =
        BindingFlags.DeclaredOnly | BindingFlags.Instance | BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic;

    private static readonly string Ours = typeof(Plugin).Namespace!;

    private readonly Dictionary<Type, object> _made = [];

    /// <summary>One that a feature has asked for, or null when none has.</summary>
    public T? Find<T>()
        where T : class => _made.GetValueOrDefault(typeof(T)) as T;

    public object? GetService(Type serviceType)
    {
        if (serviceType == typeof(TimeProvider))
        {
            return clock;
        }

        if (!IsIn(Ours, serviceType) || serviceType.IsAbstract)
        {
            return jellyfin.GetService(serviceType);
        }

        if (!_made.TryGetValue(serviceType, out var made))
        {
            Compile([serviceType, .. serviceType.GetNestedTypes(Declared)]);
            made = ActivatorUtilities.CreateInstance(this, serviceType);
            _made.Add(serviceType, made);
        }

        return made;
    }

    /// <summary>Makes a feature, once everything in its folder has shown that it fits this Jellyfin.</summary>
    public Feature Make(Type feature)
    {
        Compile(feature.Assembly.GetTypes().Where(type => IsIn(feature.Namespace!, type)));
        return (Feature)ActivatorUtilities.CreateInstance(this, feature);
    }

    // Otherwise a part of Jellyfin that is missing shows only when somebody needs it. What belongs to one system, such as Linux, may do so.
    private static void Compile(IEnumerable<Type> types)
    {
        var methods = types.Where(type => !type.ContainsGenericParameters)
            .SelectMany(type => type.GetMethods(Declared).Concat<MethodBase>(type.GetConstructors(Declared)))
            .Where(method => !method.IsAbstract && !method.ContainsGenericParameters && !method.Attributes.HasFlag(MethodAttributes.PinvokeImpl));
        foreach (var method in methods)
        {
            RuntimeHelpers.PrepareMethod(method.MethodHandle);
        }
    }

    private static bool IsIn(string space, Type type) => $"{type.Namespace}.".StartsWith($"{space}.", StringComparison.Ordinal);
}
