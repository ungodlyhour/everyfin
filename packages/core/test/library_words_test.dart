import 'package:core/core.dart';
import 'package:core/library_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  test('Choosing Name restores the whole alphabet and choosing it again reverses the order', () {
    final choices = const FilterChoices().toggle(FilterGroup.status, FilterChoice.favorite.name);
    final list = ItemQuery(sort: ItemSort.rating, startsWith: 'B', choices: choices);
    final recent = list.sortedBy(ItemSort.added);
    expect(recent.direction, SortOrder.descending);
    expect(recent.startsWith, 'B');
    final named = recent.sortedBy(ItemSort.name);
    expect(named.startsWith, isNull);
    expect(named.direction, SortOrder.ascending);
    expect(named.sortedBy(ItemSort.name).direction, SortOrder.descending);
    expect(named.choices, choices);
  });

  test('The tab, order and chosen filters use the words of the person watching', () {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'studios': 'Studios',
      'networks': 'Networks',
      'filter_is_unplayed': 'Unseen',
      'filter_is_favorite': 'Liked',
      'filter_count': 'Groups ({count})',
      'sort': 'By',
      'sort_age_rating': 'Age',
    };
    const series = BaseItemDto({'CollectionType': 'tvshows'});
    expect(describeSection(LibrarySection.studios, series), 'Networks');
    expect(describeSection(LibrarySection.studios, const BaseItemDto({})), 'Studios');
    expect(sortLabel(ItemSort.ageRating), 'By: Age');
    final choices = const FilterChoices()
        .toggle(FilterGroup.status, FilterChoice.favorite.name)
        .toggle(FilterGroup.status, FilterChoice.unplayed.name)
        .toggle(FilterGroup.genres, 'Drama');
    expect(describeFilters(FilterGroup.status, choices), 'Unseen, Liked');
    expect(describeFilters(FilterGroup.genres, choices), 'Drama');
    expect(filterLabel(choices.count), 'Groups (2)');
  });
}
