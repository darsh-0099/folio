# Catalog response fixtures

`search.xml` and `edition.xml` are structured Project Gutenberg catalog responses used
to verify metadata, explicit rights, format preference and pagination.

`openstax.json` is a limited public publisher API response fixture for Additive
Manufacturing Essentials and Algebra 1. Source: https://openstax.org/apps/cms/api/v2/pages/
with type=books.Book. Official edition links, named contributors and license URLs remain
in the JSON. The editions declare CC BY-NC-SA 4.0:
https://creativecommons.org/licenses/by-nc-sa/4.0/ . Third-party publisher text is not
relicensed by the repository's code license. No PDF or book artwork is included here.

HTTP stubs in the tests are test-only. Production catalogs use real HTTPS services.

`wolne-list.json` and `wolne-edition.json` are limited official API responses for
Bolesław Prus's *Lalka*, fetched December 10, 2026 from
https://wolnelektury.pl/api/books/ and https://wolnelektury.pl/api/books/lalka/ .
The excerpt and editorial metadata retain their source attribution. Wolne Lektury's
work, translation and editorial licenses apply independently of Folio's code license.
See https://wolnelektury.pl/info/zasady-wykorzystania/ . No book file or cover is bundled.
