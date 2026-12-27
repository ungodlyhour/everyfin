/// Where a server would be that hands out the [page]: in the folder around the one that the page is in. Null for a page that
/// has no folder of its own.
Uri? serverAround(Uri page) {
  final folder = page.resolve('.');
  if (folder.path == '/') {
    return null;
  }

  final around = folder.resolve('..');
  return around.replace(path: around.path.substring(0, around.path.length - 1));
}
