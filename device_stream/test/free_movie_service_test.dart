import 'package:device_stream/services/free_movie_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseMovies reads title, year and id', () {
    final movies = parseMovies({
      'response': {
        'docs': [
          {'identifier': 'nosferatu', 'title': 'Nosferatu', 'year': 1922},
          {'identifier': 'no_title'},
          {'title': 'no id'},
          {'identifier': 'list', 'title': ['First', 'Second'], 'year': '1931'},
        ],
      },
    });
    expect(movies.map((m) => m.id), ['nosferatu', 'no_title', 'list']);
    expect(movies[0].year, '1922');
    expect(movies[1].title, 'no_title');
    expect(movies[2].title, 'First');
    expect(movies[0].thumbnail, 'https://archive.org/services/img/nosferatu');
  });

  test('parseMovies tolerates an empty answer', () {
    expect(parseMovies({}), isEmpty);
  });

  test('parseFiles keeps videos only, largest first, and encodes the name', () {
    final files = parseFiles('film', {
      'files': [
        {'name': 'small.mp4', 'size': '100'},
        {'name': 'Big Film.mkv', 'size': '900'},
        {'name': 'poster.jpg', 'size': '5'},
        {'name': 'folder/inner.mp4', 'size': '1000'},
        {'name': 'film.ogv'},
      ],
    });
    expect(files.map((f) => f.name), ['Big Film.mkv', 'small.mp4', 'film.ogv']);
    expect(files.first.url, 'https://archive.org/download/film/Big%20Film.mkv');
    expect(files.last.size, 0);
  });
}
