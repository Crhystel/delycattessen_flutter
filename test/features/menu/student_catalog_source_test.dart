import 'package:delycattessen_flutter/features/menu/services/menu_service.dart';
import 'package:delycattessen_flutter/features/menu/services/product_catalog_source.dart';
import 'package:delycattessen_flutter/features/menu/utils/catalog_filters.dart';
import 'package:delycattessen_flutter/features/users/models/allergy_models.dart'
    as users;
import 'package:delycattessen_flutter/features/users/services/allergy_owner.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/offers_test_support.dart';

class _RecordingMenuService extends MenuService {
  final urls = <String>[];

  @override
  Future<dynamic> performGetRequest(
    String url, {
    bool requiresAuth = true,
  }) async {
    urls.add(url);
    return [
      {
        'id': 1,
        'name': 'Sanduche',
        'price': '2.50',
        'category': 'Snacks',
        'ingredients': [
          {'id': 5, 'name': 'Queso'},
        ],
        'allergens': [
          {'id': 3, 'name': 'Lácteos'},
        ],
      },
    ];
  }
}

class _FakeOwner implements AllergyOwner {
  _FakeOwner(this.allergies);

  final List<users.Allergen> allergies;

  @override
  Future<List<users.Allergen>> load() async => allergies;

  @override
  Future<List<String>> save(List<int> allergenIds) async => const [];
}

void main() {
  // ba2f13a / 661554c: the child's allergen list and the product list are two
  // different Allergen types and must both load.
  group('StudentCatalogSource', () {
    StudentCatalogSource source({
      MenuService? menu,
      List<users.Allergen> allergies = const [],
    }) => StudentCatalogSource(
      studentId: 9,
      studentName: 'Ana',
      menuService: menu,
      allergyOwner: _FakeOwner(allergies),
    );

    test('loads the products of the child asked for', () async {
      final menu = _RecordingMenuService();

      final items = await source(menu: menu).loadItems();

      expect(Uri.parse(menu.urls.single).queryParameters, {'student_id': '9'});
      expect(items.single.category, 'Snacks');
      expect(items.single.allergens.single.name, 'Lácteos');
      expect(items.single.ingredients.single.name, 'Queso');
    });

    test('marks the allergens registered for the child', () async {
      final ids = await source(
        allergies: [
          users.Allergen(id: 3, name: 'Lácteos'),
          users.Allergen(id: 8, name: 'Gluten'),
        ],
      ).loadAllergenIds();

      expect(ids, {3, 8});
    });

    test('a child without allergies has no marked allergens', () async {
      expect(await source().loadAllergenIds(), isEmpty);
    });

    test('names the child in the notices and changes id per child', () {
      expect(source().allergyOwnerLabel, 'las alergias de Ana');
      expect(source().id, 'student-9');
    });
  });

  // 661554c: products are listed under their own category only.
  group('catalog filters', () {
    final items = [
      product(1, 'Sanduche', 2, category: 'Snacks'),
      product(2, 'Cola', 1.6, category: 'Bebidas'),
      product(3, 'Papas', 1, category: 'Snacks'),
    ];

    test('keeps only the products of the chosen category', () {
      expect(filterItems(items, category: 'Snacks').map((i) => i.name), [
        'Sanduche',
        'Papas',
      ]);
    });

    test('a category without products gives an empty list', () {
      expect(filterItems(items, category: 'Postres'), isEmpty);
    });

    test('lists each category once, sorted', () {
      expect(categoriesOf(items), ['Bebidas', 'Snacks']);
    });
  });
}
