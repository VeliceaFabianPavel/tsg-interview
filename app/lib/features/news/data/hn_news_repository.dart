import '../../../core/network/json_http_client.dart';
import '../domain/news_repository.dart';
import '../domain/story_detail.dart';
import '../domain/story_page.dart';
import 'hn_mapper.dart';

/// [NewsRepository] backed by the Hacker News search API (Algolia):
///
/// * front page: `GET {base}search?tags=front_page` (with `&page=n` for the
///   pages after the first),
/// * a story and its discussion: `GET {base}items/:id`.
///
/// The brief writes the item endpoint with `http://`; the app always uses
/// `https://` (the same API), because Android and iOS refuse clear-text
/// traffic and a news reader has no reason to allow it.
class HnNewsRepository implements NewsRepository {
  HnNewsRepository(this._http, {required Uri baseUrl}) : _base = baseUrl;

  final JsonHttpClient _http;
  final Uri _base;

  /// The query string is written out exactly as in the brief.
  Uri frontPageUri(int page) =>
      _base.resolve(page == 0 ? 'search?tags=front_page' : 'search?tags=front_page&page=$page');

  Uri itemUri(int id) => _base.resolve('items/$id');

  @override
  Future<StoryPage> frontPage({int page = 0}) async {
    if (page < 0) throw ArgumentError.value(page, 'page');
    final json = await _http.getJson(frontPageUri(page));
    return HnMapper.storyPage(json);
  }

  @override
  Future<StoryDetail> story(int id) async {
    if (id <= 0) throw ArgumentError.value(id, 'id');
    final json = await _http.getJson(itemUri(id));
    return HnMapper.storyDetail(json);
  }
}
