#pragma once

#include <string>
#include <vector>

/// Where the app keeps who is signed in and everything else, made if need be. There is no such place on every TV: it
/// depends on who has installed the app which folders it may write to. The first of the `places` with settings that can
/// be read wins, so nobody has to sign in again. If none has any, it is the first that takes a file, and without one of
/// those the first of all.
std::string FindDataFolder(const std::vector<std::string>& places);

/// The places to look at for the app with that ID, installed in that folder.
std::vector<std::string> GetDataPlaces(const std::string& folder, const std::string& id);
