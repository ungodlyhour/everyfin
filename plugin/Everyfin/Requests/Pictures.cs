using System.Text.RegularExpressions;
using MediaBrowser.Common.Net;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>
/// Pictures of titles that the library does not have. They come from TMDB through the server, because the web app may load from nowhere else,
/// and so that TMDB does not learn who looks at what.
/// </summary>
internal sealed partial class Pictures(IHttpClientFactory clients)
{
    private const int LargestPicture = 10_000_000;

    private static readonly TimeSpan Patience = TimeSpan.FromSeconds(10);
    private static readonly HashSet<string> Sizes = new(StringComparer.Ordinal) { "w185", "w342", "w500", "w780", "w1280" };
    private static readonly HashSet<string> Kinds = new(StringComparer.Ordinal) { "image/jpeg", "image/png", "image/webp" };

    /// <summary>Whether it can be the name of a picture there.</summary>
    public static bool IsKnown(string size, string file) => Sizes.Contains(size) && Name().IsMatch(file);

    /// <summary>Null when it is not there.</summary>
    /// <exception cref="HttpRequestException">Nobody answers there, or not with a picture.</exception>
    public async Task<(byte[] Content, string Kind)?> Get(string size, string file, CancellationToken stop)
    {
        using var http = clients.CreateClient(NamedClient.Default);
        (http.Timeout, http.MaxResponseContentBufferSize) = (Patience, LargestPicture);
        using var answer = await http.GetAsync(new Uri($"https://image.tmdb.org/t/p/{size}/{file}"), stop);
        if (answer.StatusCode == System.Net.HttpStatusCode.NotFound)
        {
            return null;
        }

        var kind = answer.EnsureSuccessStatusCode().Content.Headers.ContentType?.MediaType;
        return kind is not null && Kinds.Contains(kind)
            ? (await answer.Content.ReadAsByteArrayAsync(stop), kind)
            : throw new HttpRequestException($"TMDB answers with {kind} for a picture");
    }

    [GeneratedRegex(@"^[A-Za-z0-9_-]{1,100}\.(?:jpg|png)\z")]
    private static partial Regex Name();
}
