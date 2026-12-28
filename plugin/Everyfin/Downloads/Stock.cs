using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>Where the films are, how much room they take, and what goes. It never gives one away that is being put there.</summary>
public sealed class Stock(Kept kept, Orders orders)
{
    private readonly Lock _turn = new();
    private readonly string _place = Path.Combine(kept.Cache, "downloads");

    public long Used => orders.Films.Sum(GetBytes);

    public FileInfo GetFile(Film film) => new(Path.Combine(_place, GetName(film)));

    /// <summary>How many seconds of a film are made.</summary>
    public double GetMade(Film film) => Read(film, folder => new Pieces(folder, film.Recipe.Seconds).Made);

    /// <summary>
    /// Whether it fits, on the disk and into what an administrator allows. While its pieces are put together there are two of it.
    /// </summary>
    public bool HasRoom(Film film, long most)
    {
        // It gets another folder when it goes on, and whoever makes it only knows the one before.
        var films = orders.Films;
        film = films.FirstOrDefault(one => one.Id == film.Id) ?? film;
        var (there, pieces) = (GetBytes(film), Read(film, folder => new Pieces(folder, film.Recipe.Seconds).Bytes));
        var whole = Math.Max(2 * Math.Max(film.Recipe.Bytes, pieces), there);
        return films.Where(one => one.Id != film.Id).Sum(GetBytes) + whole <= most && Quiet.GetFree(_place) >= Quiet.LeastRoom + whole - there;
    }

    /// <summary>
    /// The folder for the pieces of a film. It is a new one each time, and what is whole is moved there. An ffmpeg that has survived a crash of
    /// the server goes on writing into its own, also when that gets another name. Where they move from is noted first, so that none is lost when
    /// the server ends in between.
    /// </summary>
    internal string OpenFolder(Film film)
    {
        lock (_turn)
        {
            // Nobody has written into the new one yet when they were still moving there.
            var (from, name) = film.MovedFrom is null ? (film.Folder, Guid.NewGuid().ToString("N")) : (film.MovedFrom, film.Folder!);
            orders.Change(film.Id, film => film with { Folder = name, MovedFrom = from });
            var place = Directory.CreateDirectory(GetPlace(name)).FullName;
            if (from is not null && new DirectoryInfo(GetPlace(from)) is { Exists: true } before)
            {
                foreach (var file in before.GetFiles().Where(file => !Pieces.IsHalf(file)))
                {
                    file.MoveTo(Path.Combine(place, file.Name));
                }

                Delete(before);
            }

            orders.Change(film.Id, film => film with { MovedFrom = null });
            return place;
        }
    }

    /// <summary>Takes a film out of its folder and hands it to those who have ordered it.</summary>
    internal void Put(Film film, string whole)
    {
        lock (_turn)
        {
            File.Move(whole, GetFile(film).FullName, overwrite: true);
            orders.SetMade(film, GetFile(film).Length);
        }
    }

    /// <summary>Deletes what nobody wants any more, and what is half done unless it is being made.</summary>
    public void Tidy(Film? making)
    {
        lock (_turn)
        {
            if (!Directory.Exists(_place))
            {
                return;
            }

            var films = orders.Films;
            var wanted = films.Where(film => film.MadeAt is not null).Select(GetName).Concat(films.SelectMany(film => new[] { film.Folder, film.MovedFrom })).ToHashSet();
            var halves = films.Where(film => film.Folder is not null && film.Id != making?.Id).Select(film => new DirectoryInfo(GetPlace(film.Folder!))).Where(folder => folder.Exists);
            var faults = new DirectoryInfo(_place).GetFileSystemInfos().Where(one => !wanted.Contains(one.Name)).Concat(halves.SelectMany(folder => folder.GetFiles()).Where(Pieces.IsHalf)).Select(Delete).OfType<Exception>().ToArray();
            if (faults.Length > 0)
            {
                throw new AggregateException(faults);
            }
        }
    }

    /// <summary>Returns why it cannot be deleted, as the rest goes all the same.</summary>
    private static Exception? Delete(FileSystemInfo one)
    {
        try
        {
            if (one is DirectoryInfo folder)
            {
                folder.Delete(recursive: true);
            }
            else
            {
                one.Delete();
            }

            return null;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            return e;
        }
    }

    private static string GetName(Film film) => $"{film.Id}.mp4";

    private string GetPlace(string name) => Path.Combine(_place, name);

    private long GetBytes(Film film) =>
        film.MadeAt is null ? Read(film, folder => new DirectoryInfo(folder).EnumerateFiles().Sum(file => file.Exists ? file.Length : 0)) : film.Size;

    /// <summary>Looks into the folder of a film, which somebody else may take away at any moment. Then there is nothing.</summary>
    private T Read<T>(Film film, Func<string, T> read)
        where T : struct
    {
        try
        {
            return film.Folder is { } folder && Directory.Exists(GetPlace(folder)) ? read(GetPlace(folder)) : default;
        }
        catch (IOException)
        {
            return default;
        }
    }
}
