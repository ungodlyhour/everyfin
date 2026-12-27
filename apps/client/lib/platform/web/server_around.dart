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

/// What the browser keeps for the [page] goes by this name. Several servers can share an address, each in a folder of its own.
String nameOfStore(Uri page) => 'everyfin:${page.resolve('.').path}';
