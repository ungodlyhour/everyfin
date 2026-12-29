using System.Net;
using System.Net.Http.Json;
using System.Net.Sockets;
using System.Reflection;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common.Configuration;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Plugins;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests;

/// <summary>
/// A web server with nothing but the plugin in it, which it takes as Jellyfin does. It hands out the folder "web" beside the plugin, and has a
/// page of its own at /jellyfin.
/// </summary>
public sealed class WebServer : IAsyncLifetime
{
    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");
    private readonly WebApplication _app;
    private HttpClient? _client;

    public WebServer()
        : this(null)
    {
    }

    /// <summary>With these features in place of its own.</summary>
    internal WebServer(Type[]? features, Assembly? plugin = null, bool hasLostEverything = false, IPlace? jellyfin = null, Action<IServiceCollection>? configure = null)
    {
        plugin ??= typeof(Plugin).Assembly;
        Paths = jellyfin?.Jellyfin.Paths ?? JellyfinStub.Create<IApplicationPaths>(
            ("get_ConfigurationDirectoryPath", _ => At("config")), ("get_DataPath", _ => At("data")), ("get_CachePath", _ => At("cache")));

        var builder = WebApplication.CreateSlimBuilder();
        builder.WebHost.UseUrls("http://127.0.0.1:0");
        if (!hasLostEverything)
        {
            builder.Services.AddSingleton(Paths);
            builder.Services.AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("GetItemList", _ => Array.Empty<MediaBrowser.Controller.Entities.BaseItem>()),
                ("add_ItemAdded", _ => null), ("add_ItemUpdated", _ => null), ("add_ItemRemoved", _ => null),
                ("remove_ItemAdded", _ => null), ("remove_ItemUpdated", _ => null), ("remove_ItemRemoved", _ => null)));
            builder.Services.AddSingleton(JellyfinStub.Create<IUserManager>(("GetUserById", asked => Accounts.GetValueOrDefault((Guid)asked[0]!)), ("get_UsersIds", _ => People)));
            builder.Services.AddSingleton(JellyfinStub.Create<IServerApplicationHost>(("get_SystemId", _ => Id.ToString("N")), ("get_CoreStartupHasCompleted", _ => true)));
            builder.Services.AddSingleton(JellyfinStub.Create<IHttpMessageHandlerFactory>(("CreateHandler", _ => Internet.NewWay())));
        }

        jellyfin?.AddTo(builder.Services);
        var registrator = (IPluginServiceRegistrator)plugin.CreateInstance(typeof(Registrator).FullName!)!;
        registrator.RegisterServices(builder.Services, null!);
        if (features is not null)
        {
            builder.Services.AddSingleton(services => new Features(services, services.GetRequiredService<ILogger<Features>>(), features, jellyfin?.Jellyfin.Clock ?? Clock));
        }

        builder.Services.AddResponseCompression();
        builder.Services.AddControllers().AddApplicationPart(plugin).AddApplicationPart(typeof(WebServer).Assembly);
        builder.Services.AddAuthentication("test").AddScheme<AuthenticationSchemeOptions, SignIn>("test", null);
        builder.Services.AddAuthorizationBuilder().AddPolicy("RequiresElevation", policy => policy.RequireRole("Administrator"));
        builder.Logging.ClearProviders().AddProvider(Log);
        configure?.Invoke(builder.Services);
        _app = builder.Build();
        _app.Configuration["DefaultRedirectPath"] = "web/";
        _app.Use(LeadOn);
        _app.UseResponseCompression();
        _app.UseAuthentication();
        _app.UseAuthorization();
        _app.MapControllers();
    }

    public static Guid Kim { get; } = new("7a1d3c52-6f0e-4b7b-9d5e-0c1f2a3b4c5d");

    /// <summary>On which everybody is signed in, unless the header X-Device names another. X-Token is by which one.</summary>
    public const string Device = "tv";

    /// <summary>By which Jellyfin itself is known.</summary>
    public static Guid Id { get; } = new("5b0e7c9d-1f2a-4c3b-8d4e-6a7f8091a2b3");

    /// <summary>The folder of its address that Jellyfin has been told of, such as "/films".</summary>
    public string Base { get; set; } = "";

    /// <summary>Where Jellyfin leads whoever opens its bare address.</summary>
    public string OwnPage
    {
        set => _app.Configuration["DefaultRedirectPath"] = value;
    }

    /// <summary>Whose account there is.</summary>
    public List<Guid> People { get; } = [Kim];

    /// <summary>What Jellyfin knows about them.</summary>
    public Dictionary<Guid, User> Accounts { get; } = [];

    /// <summary>What answers for everything beyond this network.</summary>
    public PretendedInternet Internet { get; } = new();

    public IServiceProvider Services => _app.Services;

    public ServerLog Log { get; } = new();

    /// <summary>What the plugin goes by when it has features of the tests.</summary>
    public StandingClock Clock { get; } = new();

    internal IApplicationPaths Paths { get; }

    /// <summary>A folder or a file of this server, such as "config/everyfin.json".</summary>
    public string At(string path) => Path.Combine(_folder.FullName, path);

    public async ValueTask InitializeAsync()
    {
        foreach (var folder in new[] { "config", "data", "cache" })
        {
            _folder.CreateSubdirectory(folder);
        }

        await _app.StartAsync();
        _client = new(new SocketsHttpHandler { AllowAutoRedirect = false, AutomaticDecompression = DecompressionMethods.None })
        {
            BaseAddress = new(_app.Urls.Single()),
        };
    }

    public async ValueTask DisposeAsync()
    {
        _client?.Dispose();
        // Disposing of it alone does not wait for what the plugin is still at, which may write into the folder.
        await Stop();
        await _app.DisposeAsync();
        await Internet.DisposeAsync();
        _folder.Delete(recursive: true);
    }

    /// <summary>Ends it as Jellyfin does.</summary>
    public Task Stop() => _app.StopAsync();

    /// <summary>Makes an account, and returns who that is for <see cref="AskAs"/>.</summary>
    public string AddAccount(string name, Action<User>? change = null)
    {
        var user = new User(name, "password", "reset") { Id = Guid.NewGuid() };
        user.AddDefaultPermissions();
        user.AddDefaultPreferences();
        change?.Invoke(user);
        Accounts[user.Id] = user;
        People.Add(user.Id);
        return user.Id.ToString("N");
    }

    /// <summary>Asks for an address, with headers as "Name: value".</summary>
    public async Task<HttpResponseMessage> Ask(string address, string[]? headers = null, HttpMethod? method = null, object? content = null)
    {
        using var request = new HttpRequestMessage(method ?? HttpMethod.Get, address);
        request.Content = content is null ? null : JsonContent.Create(content);
        foreach (var header in headers ?? [])
        {
            var (name, value) = (header[..header.IndexOf(':')], header[(header.IndexOf(':') + 1)..].Trim());
            Assert.True(request.Headers.TryAddWithoutValidation(name, value));
        }

        return await _client!.SendAsync(request, TestContext.Current.CancellationToken);
    }

    /// <summary>Begins to watch, until the answer is disposed of.</summary>
    public Task<HttpResponseMessage> Watch() =>
        _client!.GetAsync("/jellyfin/film", HttpCompletionOption.ResponseHeadersRead, TestContext.Current.CancellationToken);

    /// <summary>Asks as somebody who is signed in, and returns the status with what the answer says.</summary>
    internal async Task<(HttpStatusCode Status, JsonNode? Says)> AskAs(string who, string address, HttpMethod? method = null, object? content = null, string[]? headers = null)
    {
        using var answer = await Ask(address, [$"X-Who: {who}", .. headers ?? []], method, content);
        var text = await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
        return (answer.StatusCode, text.Length == 0 ? null : JsonNode.Parse(text));
    }

    /// <summary>As Jellyfin does before anything else, and from everything outside of its folder as well.</summary>
    private Task LeadOn(HttpContext context, RequestDelegate next)
    {
        var path = context.Request.Path.Value!;
        if (path.StartsWith($"{Base}/", StringComparison.OrdinalIgnoreCase) && path.Length > Base.Length + 1)
        {
            return next(context);
        }

        Uri At(string path) => new UriBuilder("http", "jellyfin", 80, path).Uri;
        context.Response.Redirect(At(path).MakeRelativeUri(At($"{Base}/{_app.Configuration["DefaultRedirectPath"]}")).ToString());
        return context.Request.Query.ContainsKey("early") ? context.Response.StartAsync() : Task.CompletedTask;
    }

    /// <summary>Takes whoever the header X-Who names at their word: "kim", "administrator", "key", or the ID of an account.</summary>
    private sealed class SignIn(IOptionsMonitor<AuthenticationSchemeOptions> options, ILoggerFactory logger, UrlEncoder encoder)
        : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
    {
        protected override Task<AuthenticateResult> HandleAuthenticateAsync()
        {
            string? who = Request.Headers["X-Who"];
            if (who is null)
            {
                return Task.FromResult(AuthenticateResult.NoResult());
            }

            var id = Guid.TryParse(who, out var account) ? account : who == "key" ? Guid.Empty : Kim;
            var claims = new ClaimsIdentity(
                [
                    new("Jellyfin-UserId", id.ToString("N")),
                    new("Jellyfin-DeviceId", Request.Headers["X-Device"].FirstOrDefault() ?? Device),
                    new("Jellyfin-Token", Request.Headers["X-Token"].FirstOrDefault() ?? ""),
                    new(ClaimTypes.Role, who is "administrator" or "key" ? "Administrator" : "User"),
                ],
                "test");
            return Task.FromResult(AuthenticateResult.Success(new(new(claims), "test")));
        }
    }
}

/// <summary>What else there is of Jellyfin in a server, for tests that need more than people.</summary>
public interface IPlace
{
    Inside Jellyfin { get; }

    void AddTo(IServiceCollection services);
}

/// <summary>Stands for what Jellyfin itself answers.</summary>
[Route("jellyfin")]
public sealed class JellyfinController : ControllerBase
{
    [HttpGet]
    public IActionResult Get() => Content("Jellyfin");

    /// <summary>A film that somebody watches: it is open until they go.</summary>
    [HttpGet("film")]
    public async Task GetFilm()
    {
        await Response.Body.FlushAsync(HttpContext.RequestAborted);
        await Task.Delay(Timeout.Infinite, HttpContext.RequestAborted).ContinueWith(_ => { }, TaskScheduler.Default);
    }
}

/// <summary>Films go out as Jellyfin's do, which the plugin tells by the names in here.</summary>
[Route("Videos/{itemId}")]
public sealed class VideosController : ControllerBase
{
    [HttpGet("stream")]
    public async Task GetVideoStream()
    {
        await Response.WriteAsync("first ");
        await Response.WriteAsync("second");
    }

    [HttpGet("missing")]
    public IActionResult GetVideoStreamThatIsGone() => NotFound(new { why = "gone" });

    [HttpGet("AdditionalParts")]
    public IActionResult GetAdditionalPart() => Ok(new { parts = 0 });
}

/// <summary>Stands for a part of Jellyfin, and knows only what a test has told it.</summary>
public class JellyfinStub : DispatchProxy
{
    private Dictionary<string, Func<object?[], object?>> _answers = [];

    public static T Create<T>(params (string Method, Func<object?[], object?> Answer)[] answers)
        where T : class
    {
        var stub = Create<T, JellyfinStub>();
        ((JellyfinStub)(object)stub)._answers = answers.ToDictionary(one => one.Method, one => one.Answer);
        return stub;
    }

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args) => _answers[targetMethod!.Name](args ?? []);
}

/// <summary>A clock on which time passes, and whose timers ring, only when a test says so.</summary>
public sealed class StandingClock : TimeProvider
{
    /// <summary>Far longer than anything takes on a busy machine. Without an end a test that waits in vain would never say which one it is.</summary>
    public static readonly TimeSpan AtMost = TimeSpan.FromMinutes(2);

    private readonly Lock _turn = new();
    private readonly List<Bell> _bells = [];
    private readonly Dictionary<TimeSpan, TaskCompletionSource> _waiting = [];
    private TimeSpan _passed;

    public TimeSpan PutBack { get; set; }

    public override DateTimeOffset GetUtcNow() => new DateTimeOffset(2026, 12, 27, 12, 0, 0, TimeSpan.Zero) + _passed - PutBack;

    public override long GetTimestamp() => (long)(_passed.TotalSeconds * TimestampFrequency);

    public override ITimer CreateTimer(TimerCallback callback, object? state, TimeSpan dueTime, TimeSpan period) =>
        new Bell(this, () => callback(state), dueTime, period);

    public bool IsWaitingFor(TimeSpan time)
    {
        lock (_turn)
        {
            return _bells.Any(bell => bell.Due == GetUtcNow() + time);
        }
    }

    public Task WhenWaitingFor(TimeSpan time)
    {
        lock (_turn)
        {
            if (IsWaitingFor(time))
            {
                return Task.CompletedTask;
            }

            if (!_waiting.TryGetValue(time, out var waiting))
            {
                _waiting[time] = waiting = new(TaskCreationOptions.RunContinuationsAsynchronously);
            }

            return waiting.Task.WaitAsync(AtMost, TestContext.Current.CancellationToken);
        }
    }

    public void PassADay() => Pass(TimeSpan.FromDays(1));

    public void Pass(TimeSpan time)
    {
        Bell[] due;
        lock (_turn)
        {
            _passed += time;
            due = [.. _bells.Where(bell => bell.Due <= GetUtcNow())];
        }

        Assert.All(due, bell => bell.Ring());
    }

    private sealed class Bell : ITimer
    {
        private readonly StandingClock _clock;
        private readonly Action _ring;
        private TimeSpan _period;

        public Bell(StandingClock clock, Action ring, TimeSpan due, TimeSpan period)
        {
            (_clock, _ring) = (clock, ring);
            Change(due, period);
        }

        public DateTimeOffset Due { get; private set; }

        public bool Change(TimeSpan dueTime, TimeSpan period)
        {
            lock (_clock._turn)
            {
                _period = period;
                _clock._bells.Remove(this);
                if (dueTime != Timeout.InfiniteTimeSpan)
                {
                    Due = _clock.GetUtcNow() + dueTime;
                    _clock._bells.Add(this);
                    if (_clock._waiting.Remove(dueTime, out var waiting))
                    {
                        waiting.SetResult();
                    }
                }
            }

            return true;
        }

        public void Ring()
        {
            Change(_period, _period);
            _ring();
        }

        public void Dispose() => Change(Timeout.InfiniteTimeSpan, Timeout.InfiniteTimeSpan);

        public ValueTask DisposeAsync()
        {
            Dispose();
            return ValueTask.CompletedTask;
        }
    }
}

/// <summary>Stands for every address on the internet, and answers with what a test has put there.</summary>
public sealed class PretendedInternet : IAsyncDisposable
{
    private static readonly X509Certificate2 Certificate = NewCertificate();

    private readonly Lazy<Task<WebApplication>> _app;

    public PretendedInternet() => _app = new(Start);

    public List<string> Asked { get; } = [];

    /// <summary>Null when nobody is there.</summary>
    public Func<HttpResponseMessage>? Answer { get; set; }

    /// <summary>The way there that Jellyfin has made for itself.</summary>
    public HttpMessageHandler NewWay() => new WayWithALog(new SocketsHttpHandler
    {
        ConnectCallback = Connect,
        SslOptions = new() { RemoteCertificateValidationCallback = (_, shown, _, _) => Certificate.Equals(shown) },
    });

    public async ValueTask DisposeAsync()
    {
        if (_app.IsValueCreated)
        {
            await (await _app.Value).DisposeAsync();
        }
    }

    private static X509Certificate2 NewCertificate()
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var now = DateTimeOffset.UtcNow;
        return new CertificateRequest("CN=internet", key, HashAlgorithmName.SHA256).CreateSelfSigned(now.AddDays(-1), now.AddDays(1));
    }

    private async Task<WebApplication> Start()
    {
        var builder = WebApplication.CreateSlimBuilder();
        builder.WebHost.ConfigureKestrel(server => server.Listen(IPAddress.Loopback, 0, address => address.UseHttps(Certificate)));
        builder.Logging.ClearProviders();
        var app = builder.Build();
        app.Run(async context =>
        {
            Asked.Add($"https://{context.Request.Host}{context.Request.Path}{context.Request.QueryString}");
            using var answer = Answer!();
            context.Response.StatusCode = (int)answer.StatusCode;
            context.Response.Headers.Location = $"{answer.Headers.Location}";
            context.Response.ContentType = $"{answer.Content.Headers.ContentType}";
            await answer.Content.CopyToAsync(context.Response.Body);
        });
        await app.StartAsync();
        return app;
    }

    private async ValueTask<Stream> Connect(SocketsHttpConnectionContext context, CancellationToken stop)
    {
        if (Answer is null)
        {
            throw new HttpRequestException("Nobody is there");
        }

        var socket = new Socket(SocketType.Stream, ProtocolType.Tcp);
        await socket.ConnectAsync(IPAddress.Loopback, new Uri((await _app.Value).Urls.Single()).Port, stop);
        return new NetworkStream(socket, ownsSocket: true);
    }

    /// <summary>Jellyfin has several of these around each.</summary>
    private sealed class WayWithALog(HttpMessageHandler way) : DelegatingHandler(way);
}

/// <summary>What the plugin has written into the log of the server.</summary>
public sealed class ServerLog : ILoggerProvider, ILogger
{
    private readonly Lock _turn = new();
    private readonly List<string> _lines = [];

    public int Warnings { get; private set; }

    public string[] Lines
    {
        get
        {
            lock (_turn)
            {
                return [.. _lines];
            }
        }
    }

    public ILogger CreateLogger(string categoryName) => categoryName.StartsWith("Jellyfin.Plugin.Everyfin", StringComparison.Ordinal)
        ? this
        : Microsoft.Extensions.Logging.Abstractions.NullLogger.Instance;

    public IDisposable? BeginScope<TState>(TState state)
        where TState : notnull => null;

    public bool IsEnabled(LogLevel logLevel) => true;

    public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
    {
        lock (_turn)
        {
            if (logLevel == LogLevel.Warning)
            {
                Warnings++;
            }

            _lines.Add($"{formatter(state, exception)}: {exception?.Message}");
        }
    }

    public void Dispose()
    {
    }
}
