import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/admin_session.dart';
import '../services/api_client.dart';
import '../widgets/admin_widgets.dart';
import '../widgets/rich_text_editor.dart';
import 'catalog_category_selection_screen.dart';

/// Which API and submit path the shared admin product form should use.
/// Sellers use the same product form as admins; store offers are managed in
/// the dedicated seller offer form after the master product exists.
enum CatalogProductFormMode {
  admin,
  sellerCreate,
  sellerEditOwn,
  sellerEditRequest,
}

class CatalogProductFormScreen extends StatefulWidget {
  const CatalogProductFormScreen({
    super.key,
    required this.session,
    this.product,
    this.initialCategoryId,
    this.mode = CatalogProductFormMode.admin,
  });

  final AdminSession session;
  final Map<String, dynamic>? product;
  final String? initialCategoryId;
  final CatalogProductFormMode mode;

  @override
  State<CatalogProductFormScreen> createState() =>
      _CatalogProductFormScreenState();
}

class _CatalogProductFormScreenState extends State<CatalogProductFormScreen> {
  bool get _isSeller => widget.mode != CatalogProductFormMode.admin;
  bool get _sellerCreate => widget.mode == CatalogProductFormMode.sellerCreate;
  bool get _sellerOwnedEdit =>
      widget.mode == CatalogProductFormMode.sellerEditOwn;
  bool get _sellerEditRequest =>
      widget.mode == CatalogProductFormMode.sellerEditRequest;

  final _formKey = GlobalKey<FormState>();
  final String _uploadInstanceId =
      'adminapp-${DateTime.now().microsecondsSinceEpoch}';
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _carriers = [];
  List<Map<String, dynamic>> _units = [];
  List<Map<String, dynamic>> _sets = [];
  List<Map<String, dynamic>> _existingVariants = [];
  final Map<String, dynamic> _values = {};
  final Map<String, List<String>> _axisValues = {};
  final Map<String, Map<String, dynamic>> _variantDrafts = {};
  final Set<String> _selectedThemeCodes = {};
  final Map<String, Set<String>> _rowSelectedFields = {};
  String? _categoryId;
  String _status = 'active';
  int _step = 0;
  bool _hasVariants = false;
  bool _loadedHasVariants = false;
  bool _loading = true;
  bool _loadingAttributes = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.product != null;

  List<Map<String, dynamic>> get _allFields {
    final fields = <Map<String, dynamic>>[];
    for (final set in _sets) {
      for (final group in _maps(set['groups'])) {
        _walkFields(group, fields);
      }
    }
    final seen = <String>{};
    return fields.where((field) {
      final code = _code(field);
      return code.isNotEmpty && seen.add(code);
    }).toList();
  }

  /// All attributes flagged as variant themes, plus legacy saved theme codes.
  List<Map<String, dynamic>> get _availableVariantAxes {
    final axes = _allFields
        .where(
          (field) => field['isVariant'] == true && field['isOffer'] != true,
        )
        .toList();
    final existingThemes =
        _values['variantThemes'] ?? widget.product?['variantThemes'];
    if (existingThemes is List) {
      for (final rawCode in existingThemes) {
        final code = _camel(rawCode.toString());
        if (axes.any((field) => _code(field) == code)) continue;
        final savedField = _allFields.where((field) => _code(field) == code);
        if (savedField.isNotEmpty) axes.add(savedField.first);
      }
    }
    return axes;
  }

  /// Themes the user selected to fill values for and generate combinations.
  List<Map<String, dynamic>> get _variantAxes => _availableVariantAxes
      .where((axis) => _selectedThemeCodes.contains(_code(axis)))
      .toList();

  List<Map<String, dynamic>> get _candidateVariantAttributeFields => _allFields
      .where(
        (field) =>
            field['isOffer'] != true &&
            field['isVariantAttribute'] == true &&
            field['isVariant'] != true &&
            (field['_groupCode']?.toString().toLowerCase() ?? '') !=
                'productcode' &&
            (field['_groupCode']?.toString().toLowerCase() ?? '') !=
                'inventory',
      )
      .toList();

  List<Map<String, dynamic>> get _variantFields {
    final fields = <Map<String, dynamic>>[];
    for (final field in _allFields) {
      if (field['isOffer'] == true) continue;
      final groupCode = field['_groupCode']?.toString().toLowerCase() ?? '';
      // Product codes, stock and axes are inherently per variant.
      if (field['isVariant'] == true ||
          groupCode == 'inventory' ||
          groupCode == 'productcode') {
        fields.add(field);
        continue;
      }
      // Every isVariantAttribute field is available to add per variant row.
      if (field['isVariantAttribute'] == true) {
        fields.add(field);
      }
    }
    return fields;
  }

  /// Forced per-variant fields (axes, product code and stock) that are always
  /// filled for every row; row attributes are selected individually.
  List<Map<String, dynamic>> get _forcedVariantFields {
    final candidateCodes = _candidateVariantAttributeFields
        .map(_code)
        .toSet();
    return _variantFields
        .where(
          (field) =>
              field['isVariant'] != true &&
              !candidateCodes.contains(_code(field)),
        )
        .toList();
  }

  List<Map<String, dynamic>> get _attributeSteps => _sets.where((set) {
    if (_hasVariants &&
        _camel(set['code']?.toString() ?? '').toLowerCase() == 'inventory') {
      return false;
    }
    return _fieldsForSet(set).isNotEmpty;
  }).toList();

  int get _variantStep => _attributeSteps.length;

  int get _stepCount => _attributeSteps.length + (_hasVariants ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initialCategoryId;
    if (_categoryId != null) _values['categoryId'] = _categoryId;
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic value) =>
      value is List ? value.map(asJsonMap).toList() : <Map<String, dynamic>>[];

  String _code(Map<String, dynamic> field) =>
      _camel(field['code']?.toString() ?? '');

  bool _isCategoryAttribute(Map<String, dynamic> field) =>
      field['type']?.toString().toLowerCase() == 'category' ||
      const {'category', 'categoryid'}.contains(_code(field).toLowerCase());

  String _camel(String code) => code.replaceAllMapped(
    RegExp(r'_([a-z])'),
    (match) => match.group(1)!.toUpperCase(),
  );

  void _walkFields(Map<String, dynamic> group, List<Map<String, dynamic>> out) {
    final groupCode = _camel(group['code']?.toString() ?? '');
    out.addAll(
      _maps(group['attributes'])
          .map((field) => {...field, '_groupCode': groupCode}),
    );
    for (final child in _maps(group['children'])) {
      _walkFields(child, out);
    }
  }

  Future<void> _load() async {
    try {
      final productId = widget.product?['_id']?.toString() ?? '';
      final productPath = _sellerOwnedEdit
          ? '/api/sellers/me/catalog/products/${Uri.encodeComponent(productId)}'
          : _sellerEditRequest
          ? '/api/sellers/me/catalog/products/${Uri.encodeComponent(productId)}/edit-request'
          : '/api/products/${Uri.encodeComponent(productId)}';
      final results = await Future.wait<dynamic>([
        widget.session.api.get(
          _isSeller ? '/api/catalog/categories/tree' : '/api/categories/tree',
        ),
        widget.session.api.get(
          _isSeller ? '/api/catalog/brands' : '/api/brands',
        ),
        widget.session.api.get(
          _isSeller ? '/api/sellers/me/carriers' : '/api/carriers',
        ),
        widget.session.api.get('/api/units'),
        if (_isEdit) widget.session.api.get(productPath),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = _maps(results[0]);
        _brands = _maps(results[1])
            .where((brand) => brand['status'] == 'active')
            .toList();
        _carriers = _maps(results[2]);
        _units = _maps(results[3]);
      });
      if (_isEdit) {
        Map<String, dynamic> product;
        Map<String, dynamic> changes = {};
        if (_sellerEditRequest) {
          final wrapper = asJsonMap(results[4]);
          product = asJsonMap(wrapper['product']);
          changes = asJsonMap(asJsonMap(wrapper['request'])['changes']);
        } else if (_sellerOwnedEdit) {
          final wrapper = asJsonMap(results[4]);
          if (wrapper['canEditProduct'] == false) {
            throw const ApiException(
              'This product is not waiting for an edit from your store.',
            );
          }
          product = asJsonMap(wrapper['product']);
        } else {
          product = asJsonMap(results[4]);
        }
        final category = product['categoryId'];
        final categoryId = category is Map
            ? asJsonMap(category)['_id']?.toString()
            : category?.toString();
        final nestedAttributes = asJsonMap(product['attributes']);
        _values.addAll(nestedAttributes);
        _values.addAll(product);
        // The catalogue API stores the product code as { type, value } while
        // the category form edits flat fields; hydrate both so edit shows the
        // saved code and re-saves it correctly.
        final savedProductCode = asJsonMap(product['productCode']);
        if (savedProductCode.isNotEmpty) {
          _values['type'] = savedProductCode['type'] ?? _values['type'];
          _values['value'] = savedProductCode['value'] ?? _values['value'];
        }
        _categoryId = categoryId;
        _status = _normalizeStatus(product['status']);
        _loadedHasVariants = product['hasVariants'] == true;
        _existingVariants = _maps(product['variants']);
        if (changes.isNotEmpty) {
          _values.addAll(changes);
          if (changes['variants'] is List) {
            _existingVariants = _maps(changes['variants']);
            _loadedHasVariants =
                changes['hasVariants'] == true || _existingVariants.isNotEmpty;
          } else if (changes.containsKey('hasVariants')) {
            _loadedHasVariants = changes['hasVariants'] == true;
          }
        }
        if (categoryId != null) await _loadAttributeSets(categoryId);
      } else if (_categoryId != null) {
        await _loadAttributeSets(_categoryId!);
      }
      if (mounted) setState(() => _loading = false);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load the product form.';
          _loading = false;
        });
      }
    }
  }

  String _normalizeStatus(dynamic value) {
    final raw = value is Map ? asJsonMap(value)['value'] : value;
    final status = raw?.toString().trim().toLowerCase() ?? 'draft';
    return const {'active', 'draft', 'inactive'}.contains(status)
        ? status
        : 'draft';
  }

  Future<void> _loadAttributeSets(String categoryId) async {
    setState(() {
      _loadingAttributes = true;
      _sets = [];
      _axisValues.clear();
      _variantDrafts.clear();
      _selectedThemeCodes.clear();
      _rowSelectedFields.clear();
      _step = 0;
      _error = null;
    });
    try {
      final data = await widget.session.api.get(
        _isSeller
            ? '/api/catalog/categories/${Uri.encodeComponent(categoryId)}/attribute-sets'
            : '/api/categories/${Uri.encodeComponent(categoryId)}/attribute-sets',
      );
      if (!mounted) return;
      final sets = _maps(data)
        ..sort((left, right) {
          final order = (num.tryParse(left['sortOrder']?.toString() ?? '') ?? 0)
              .compareTo(
                num.tryParse(right['sortOrder']?.toString() ?? '') ?? 0,
              );
          if (order != 0) return order;
          final leftId =
              left['id']?.toString() ?? left['_id']?.toString() ?? '';
          final rightId =
              right['id']?.toString() ?? right['_id']?.toString() ?? '';
          return leftId.compareTo(rightId);
        });
      setState(() {
        _sets = sets;
        // Like the web admin: variant mode comes from the loaded product
        // (saved flag or existing variant rows), while the category property
        // exposes the category-defined "Has variants" boolean field that
        // toggles it.
        _hasVariants = _loadedHasVariants || _existingVariants.isNotEmpty;
        _values['hasVariants'] = _hasVariants;
        if (_categoryId != null) {
          _values.putIfAbsent('categoryId', () => _categoryId);
          for (final field in _allFields.where(
            (field) =>
                _isCategoryAttribute(field) && field['isRequired'] == true,
          )) {
            final code = _code(field);
            if (_empty(_values[code])) _values[code] = _categoryId;
          }
          if (_allFields.any(
            (field) => _code(field) == 'status' && field['isRequired'] == true,
          )) {
            _values.putIfAbsent('status', () => 'draft');
          }
        }
      });
      if (_isEdit) _seedExistingVariants();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loadingAttributes = false);
    }
  }

  void _seedExistingVariants() {
    // Restore the themes used by a saved product, falling back to the theme
    // columns present in its variant rows.
    _selectedThemeCodes.clear();
    final savedThemes =
        _values['variantThemes'] ?? widget.product?['variantThemes'];
    if (savedThemes is List) {
      for (final raw in savedThemes) {
        final code = _camel(raw.toString());
        if (code.isNotEmpty) _selectedThemeCodes.add(code);
      }
    }
    for (final axis in _availableVariantAxes) {
      final code = _code(axis);
      if (_existingVariants.any(
        (variant) => (variant[code]?.toString() ?? '').trim().isNotEmpty,
      )) {
        _selectedThemeCodes.add(code);
      }
    }
    _selectedThemeCodes.removeWhere(
      (code) => !_availableVariantAxes.any((axis) => _code(axis) == code),
    );
    // Axis values saved with the product are the canonical source (the web
    // admin persists them as variantValues { code: [values] } or {k,v} rows).
    final variantValues = _values['variantValues'];
    if (variantValues is Map) {
      variantValues.forEach((key, value) {
        final code = _camel(key.toString());
        if (code.isEmpty || value == null) return;
        final values = value is List
            ? value.map((item) => item.toString()).toList()
            : [value.toString()];
        if (values.isNotEmpty) _axisValues[code] = values;
      });
    } else if (variantValues is List) {
      for (final raw in variantValues) {
        final item = asJsonMap(raw);
        final code = _camel(item['k']?.toString() ?? '');
        final value = item['v'];
        if (code.isEmpty || value == null) continue;
        _axisValues[code] = value is List
            ? value.map((item) => item.toString()).toList()
            : [value.toString()];
      }
    }
    for (final axis in _variantAxes) {
      final code = _code(axis);
      final values = <String>{...(_axisValues[code] ?? const <String>[])};
      for (final variant in _existingVariants) {
        final value = variant[code];
        if (value != null && value.toString().isNotEmpty) {
          values.add(value.toString());
        }
      }
      if (values.isNotEmpty) _axisValues[code] = values.toList();
    }
    for (final variant in _existingVariants) {
      final key = _variantKey(variant);
      if (key.isNotEmpty) {
        _variantDrafts[key] = Map<String, dynamic>.from(variant);
      }
    }
  }

  String _variantKey(Map<String, dynamic> variant) => _variantAxes
      .map((axis) => variant[_code(axis)]?.toString() ?? '')
      .join('\u001f');

  List<Map<String, String>> _combinations() {
    final axes = _variantAxes;
    if (axes.isEmpty) {
      // No themes configured at all: one manual variant row is still useful.
      // Themes available but none selected: wait for the user to select one.
      return _availableVariantAxes.isEmpty ? const [{}] : const [];
    }
    var rows = <Map<String, String>>[{}];
    for (final axis in axes) {
      final code = _code(axis);
      final selected = _axisValues[code] ?? const <String>[];
      if (selected.isEmpty) return [];
      rows = [
        for (final row in rows)
          for (final value in selected) {...row, code: value},
      ];
      if (rows.length > 100) return rows.take(100).toList();
    }
    return rows;
  }

  Map<String, dynamic> _variantDraft(Map<String, String> combination) {
    final key = _variantAxes.isEmpty ? '__single__' : _variantKey(combination);
    final existing = _variantDrafts[key];
    if (existing != null) return existing;
    Map<String, dynamic>? seeded;
    for (final variant in _existingVariants) {
      if (_variantKey(variant) == key) {
        seeded = variant;
        break;
      }
    }
    final draft = <String, dynamic>{
      ...?seeded,
      'variantId':
          seeded?['variantId']?.toString() ??
          'variant-${DateTime.now().microsecondsSinceEpoch}-${_variantDrafts.length}',
      ...combination,
    };
    if (_variantDrafts.isEmpty) {
      for (final field in _forcedVariantFields) {
        final code = _code(field);
        if (draft[code] == null && _values[code] != null) {
          draft[code] = _values[code];
        }
      }
    }
    _variantDrafts[key] = draft;
    return draft;
  }

  bool _empty(dynamic value) {
    if (value == null || value == '') return true;
    if (value is List) return value.isEmpty;
    if (value is Map && value.containsKey('value')) {
      return _empty(value['value']);
    }
    return false;
  }

  bool _isValidBarcode(String value, String type) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return false;
    final normalizedType = type.trim().toUpperCase();
    if (normalizedType == 'MODEL') return true;
    final effectiveType = switch (normalizedType) {
      'EAN-13' || 'ISBN-13' => 'EAN-13',
      'UPC-A' => 'UPC-A',
      'EAN-8' => 'EAN-8',
      _ => switch (digits.length) {
        13 => 'EAN-13',
        12 => 'UPC-A',
        8 => 'EAN-8',
        _ => '',
      },
    };
    final expectedLength = switch (effectiveType) {
      'EAN-13' => 13,
      'UPC-A' => 12,
      'EAN-8' => 8,
      _ => 0,
    };
    if (expectedLength == 0 || digits.length != expectedLength) return false;
    if (normalizedType == 'ISBN-13' &&
        !digits.startsWith('978') &&
        !digits.startsWith('979')) {
      return false;
    }
    final body = digits.substring(0, digits.length - 1);
    var sum = 0;
    for (
      var index = body.length - 1, distance = 0;
      index >= 0;
      index--, distance++
    ) {
      sum += int.parse(body[index]) * (distance.isEven ? 3 : 1);
    }
    final check = (10 - (sum % 10)) % 10;
    return digits.endsWith(check.toString());
  }

  bool _hasInvalidProductCode(Map<String, dynamic> group) {
    final code = _camel(group['code']?.toString() ?? '').toLowerCase();
    if (code == 'productcode') {
      final fields = _maps(group['attributes']);
      final typeField = fields.where((field) => _code(field) == 'type');
      final valueField = fields.where((field) => _code(field) == 'value');
      if (typeField.isNotEmpty && valueField.isNotEmpty) {
        final type = _values[_code(typeField.first)]?.toString() ?? '';
        final value = _values[_code(valueField.first)]?.toString() ?? '';
        if (type.isNotEmpty &&
            value.isNotEmpty &&
            !_isValidBarcode(value, type)) {
          return true;
        }
      }
    }
    for (final child in _maps(group['children'])) {
      if (_hasInvalidProductCode(child)) return true;
    }
    return false;
  }

  List<Map<String, dynamic>> _fieldsForSet(Map<String, dynamic> set) {
    final fields = <Map<String, dynamic>>[];
    for (final group in _maps(set['groups'])) {
      _walkFields(group, fields);
    }
    return fields.where((field) {
      final groupCode = field['_groupCode']?.toString().toLowerCase() ?? '';
      final code = _code(field).toLowerCase();
      if (_isCategoryAttribute(field)) return false;
      if (field['isOffer'] == true ||
          code == 'offerids' ||
          code == 'offers' ||
          code == 'relationshiptype' ||
          code == 'relationtype' ||
          const {
            'variantthemes',
            'variantfields',
            'variants',
          }.contains(groupCode)) {
        return false;
      }
      if (!_hasVariants) return true;
      if (groupCode == 'inventory') return false;
      // Only attributes explicitly selected as per-variant are collected in
      // the variants step; the rest stay shared product-level values.
      final variantCodes = _variantFields.map(_code).toSet();
      return !variantCodes.contains(_code(field));
    }).toList();
  }

  List<Map<String, dynamic>> _fieldsForGroup(
    Map<String, dynamic> group, {
    required bool variants,
  }) {
    final groupCode = _camel(group['code']?.toString() ?? '').toLowerCase();
    if (const {
      'variantthemes',
      'variantfields',
      'variants',
    }.contains(groupCode)) {
      return const [];
    }
    return _maps(group['attributes']).where((field) {
      final code = _code(field).toLowerCase();
      if (_isCategoryAttribute(field)) return false;
      if (field['isOffer'] == true ||
          code == 'offerids' ||
          code == 'offers' ||
          code == 'relationshiptype' ||
          code == 'relationtype') {
        return false;
      }
      final perVariant =
          groupCode == 'inventory' ||
          groupCode == 'productcode' ||
          field['isVariant'] == true ||
          field['isVariantAttribute'] == true;
      return variants ? perVariant : (!_hasVariants || !perVariant);
    }).toList();
  }

  bool _validateStep(int index) {
    if (index < _attributeSteps.length) {
      final set = _attributeSteps[index];
      final missing = _fieldsForSet(set).where((field) {
        if (field['isRequired'] != true) return false;
        if (_hasVariants &&
            _variantFields.any(
              (variantField) => _code(variantField) == _code(field),
            )) {
          return false;
        }
        return _empty(_values[_code(field)]);
      }).toList();
      if (missing.isNotEmpty) {
        _message(
          'Complete required fields: ${missing.map((field) => field['name'] ?? field['code']).join(', ')}.',
        );
        return false;
      }
      if (_maps(set['groups']).any(_hasInvalidProductCode)) {
        _message('Enter a valid barcode for the selected product code type.');
        return false;
      }
      return true;
    }
    if (index == _variantStep && _hasVariants) {
      if (_availableVariantAxes.isNotEmpty && _variantAxes.isEmpty) {
        _message('Select at least one variant theme.');
        return false;
      }
      final combinations = _combinations();
      if (combinations.isEmpty) {
        _message('Enter at least one value for each selected variant theme.');
        return false;
      }
      for (final combination in combinations) {
        final row = _variantDraft(combination);
        final missing = _variantFields.where((field) {
          if (field['isRequired'] != true) return false;
          final code = _code(field);
          if (_variantAxes.any((axis) => _code(axis) == code)) return false;
          return _empty(row[code]);
        }).toList();
        if (missing.isNotEmpty) {
          _message(
            'Complete ${missing.first['name'] ?? missing.first['code']} for every variant.',
          );
          return false;
        }
      }
    }
    return true;
  }

  Future<void> _next() async {
    if (!_validateStep(_step)) return;
    if (_step < _stepCount - 1) setState(() => _step++);
  }

  Map<String, dynamic> _sellerCreatePayload(Map<String, dynamic> payload) {
    final values = Map<String, dynamic>.from(payload)
      ..remove('_id')
      ..remove('status');
    final brandRaw = values['brand'] ?? values['brandId'];
    final brandId = brandRaw is Map
        ? asJsonMap(brandRaw)['_id']?.toString()
        : brandRaw?.toString();
    final productCodeRaw = values['productCode'];
    final typeValue = values['type']?.toString() ?? '';
    final codeValue = values['value']?.toString() ?? '';
    final productCode = productCodeRaw is Map
        ? Map<String, dynamic>.from(asJsonMap(productCodeRaw))
        : (typeValue.isNotEmpty && codeValue.isNotEmpty
              ? {'type': typeValue, 'value': codeValue}
              : null);
    final imagesRaw = values['images'];
    return {
      'name': values['name']?.toString() ?? '',
      'categoryId': _categoryId,
      'brandId': brandId ?? '',
      'productCode': productCode,
      'images': imagesRaw is List
          ? imagesRaw.map((image) => image.toString()).toList()
          : <String>[],
      'description': values['description']?.toString() ?? '',
      'shortDescription': values['shortDescription']?.toString() ?? '',
      'hasVariants': _hasVariants,
      'productAttributes': values,
      'variants': values['variants'],
      'createOffer': false,
    };
  }

  Future<void> _save() async {
    if (_categoryId == null) {
      _message('Choose a category first.');
      return;
    }
    if (_stepCount == 0) {
      _message('This category has no configured product attributes.');
      return;
    }
    for (var index = 0; index < _stepCount; index++) {
      if (!_validateStep(index)) {
        setState(() => _step = index);
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final payload = <String, dynamic>{
      ..._values,
      'categoryId': _categoryId,
      if (!_isSeller) 'status': _status,
      'hasVariants': _hasVariants,
      if (_isEdit && !_isSeller) '_id': widget.product!['_id'].toString(),
    };
    if (_hasVariants) {
      final combinations = _combinations();
      payload['variantThemes'] = _variantAxes.map(_code).toList();
      payload['variantValues'] = {
        for (final axis in _variantAxes)
          _code(axis): _axisValues[_code(axis)] ?? <String>[],
      };
      payload['variants'] = combinations.map((combination) {
        final row = Map<String, dynamic>.from(_variantDraft(combination));
        row.addAll(combination);
        return row;
      }).toList();
      for (final field in _variantFields) {
        payload.remove(_code(field));
      }
    } else {
      payload.remove('variants');
      payload.remove('variantThemes');
      payload.remove('variantValues');
    }
    try {
      if (_isSeller) {
        if (_sellerCreate) {
          // Master product first: the store offer is added afterwards from
          // the dedicated "Your offer" form.
          final response = await widget.session.api.post(
            '/api/sellers/me/catalog-products',
            body: _sellerCreatePayload(payload),
          );
          final product = asJsonMap(asJsonMap(response)['product'] ?? response);
          final id = product['_id']?.toString() ?? '';
          if (!mounted) return;
          Navigator.of(context).pop(id);
        } else if (_sellerEditRequest) {
          final changes = Map<String, dynamic>.from(payload)..remove('_id');
          await widget.session.api.post(
            '/api/sellers/me/catalog/products/${Uri.encodeComponent(widget.product!['_id'].toString())}/edit-request',
            body: {'changes': changes},
          );
          if (!mounted) return;
          Navigator.of(context).pop(true);
        } else {
          await widget.session.api.patch(
            '/api/sellers/me/catalog-products/${Uri.encodeComponent(widget.product!['_id'].toString())}',
            body: payload,
          );
          if (!mounted) return;
          Navigator.of(context).pop(true);
        }
      } else if (_isEdit) {
        await widget.session.api.patch(
          '/api/products/${Uri.encodeComponent(widget.product!['_id'].toString())}',
          body: payload,
        );
        if (!mounted) return;
        Navigator.of(context).pop(true);
      } else {
        await widget.session.api.post('/api/products', body: payload);
        if (!mounted) return;
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save this product.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _changeValue(String code, dynamic value, {Map<String, dynamic>? row}) {
    setState(() {
      if (row == null) {
        _values[code] = value;
      } else {
        row[code] = value;
        // Editing a row attribute keeps it selected for this variant even when
        // the field is temporarily emptied while typing.
        if (_candidateVariantAttributeFields.any(
          (field) => _code(field) == code,
        )) {
          final key = _variantAxes.isEmpty ? '__single__' : _variantKey(row);
          _rowSelectedFields.putIfAbsent(key, () => <String>{}).add(code);
        }
      }
    });
  }

  ({int total, int complete, List<String> missing})? _currentStepRequirement() {
    if (_step < _attributeSteps.length) {
      final fields = _fieldsForSet(_attributeSteps[_step]);
      final required = fields.where((field) {
        if (field['isRequired'] != true) return false;
        if (_hasVariants &&
            _variantFields.any(
              (variantField) => _code(variantField) == _code(field),
            )) {
          return false;
        }
        return true;
      }).toList();
      if (required.isEmpty) return null;
      final missing = required
          .where((field) => _empty(_values[_code(field)]))
          .map((field) => (field['name'] ?? field['code']).toString())
          .toList();
      return (
        total: required.length,
        complete: required.length - missing.length,
        missing: missing,
      );
    }
    if (_hasVariants) {
      final combinations = _combinations();
      if (combinations.isEmpty) return null;
      final required = _variantFields.where((field) {
        if (field['isRequired'] != true) return false;
        return !_variantAxes.any((axis) => _code(axis) == _code(field));
      }).toList();
      if (required.isEmpty) return null;
      var complete = 0;
      final missing = <String>[];
      for (final combination in combinations) {
        final row = _variantDraft(combination);
        var rowComplete = true;
        for (final field in required) {
          if (_empty(row[_code(field)])) {
            rowComplete = false;
            final label = (field['name'] ?? field['code']).toString();
            if (!missing.contains(label)) missing.add(label);
          }
        }
        if (rowComplete) complete++;
      }
      return (total: combinations.length, complete: complete, missing: missing);
    }
    return null;
  }

  String? get _stepStatusLabel {
    final progress = _currentStepRequirement();
    if (progress == null) return null;
    return _step < _attributeSteps.length
        ? '${progress.complete}/${progress.total} required'
        : '${progress.complete}/${progress.total} variants';
  }

  Widget _categorySelectorRow() {
    final name = _selectedCategoryName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.category_outlined),
          title: Text(
            name ?? 'Choose category',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: const Text('Category defines this product’s fields.'),
          trailing: _isSeller && !_sellerCreate
              ? null
              : TextButton(
                  onPressed: _saving ? null : _changeCategory,
                  child: Text(_categoryId == null ? 'Choose' : 'Change'),
                ),
        ),
      ),
    );
  }

  Future<void> _changeCategory() async {
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CatalogCategorySelectionScreen(
          session: widget.session,
          sellerMode: _isSeller,
        ),
      ),
    );
    if (selected == null || selected == _categoryId || !mounted) return;
    setState(() {
      _categoryId = selected;
      _values['categoryId'] = selected;
      _existingVariants = [];
      _loadedHasVariants = false;
      _axisValues.clear();
      _variantDrafts.clear();
      _selectedThemeCodes.clear();
      _rowSelectedFields.clear();
      _hasVariants = false;
      _step = 0;
    });
    await _loadAttributeSets(selected);
  }

  void _setHasVariantsFromSchema(bool enabled) {
    setState(() {
      _hasVariants = enabled;
      _values['hasVariants'] = enabled;
      if (!enabled) return;
      for (final axis in _variantAxes) {
        final code = _code(axis);
        final raw = _values[code];
        if (raw != null && raw.toString().isNotEmpty) {
          _axisValues[code] = raw is List
              ? raw.map((value) => value.toString()).toList()
              : [raw.toString()];
        }
        final existing = <String>{...(_axisValues[code] ?? const <String>[])};
        for (final variant in _existingVariants) {
          final value = variant[code];
          if (value != null && value.toString().isNotEmpty) {
            existing.add(value.toString());
          }
        }
        if (existing.isNotEmpty) _axisValues[code] = existing.toList();
      }
    });
  }

  void _toggleTheme(String code, bool selected) {
    setState(() {
      if (selected) {
        _selectedThemeCodes.add(code);
        final raw = _values[code];
        if ((_axisValues[code] ?? const <String>[]).isEmpty &&
            raw != null &&
            raw.toString().trim().isNotEmpty) {
          _axisValues[code] = raw is List
              ? raw.map((value) => value.toString()).toList()
              : [raw.toString()];
        }
      } else {
        _selectedThemeCodes.remove(code);
      }
    });
  }

  void _addRowVariantField(String rowKey, String code) {
    setState(() {
      _rowSelectedFields.putIfAbsent(rowKey, () => <String>{}).add(code);
    });
  }

  void _removeRowVariantField(
    String rowKey,
    Map<String, dynamic> row,
    String code,
  ) {
    setState(() {
      _rowSelectedFields[rowKey]?.remove(code);
      row.remove(code);
    });
  }

  Set<String> _selectedRowVariantFieldCodes(
    String rowKey,
    Map<String, dynamic> row,
  ) {
    final selected = <String>{
      ..._candidateVariantAttributeFields
          .where((field) => field['isRequired'] == true)
          .map(_code),
      ...(_rowSelectedFields[rowKey] ?? const <String>{}),
    };
    for (final field in _candidateVariantAttributeFields) {
      final code = _code(field);
      if (!_empty(row[code])) selected.add(code);
    }
    return selected;
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String get _stepTitle {
    if (_step < _attributeSteps.length) {
      return _attributeSteps[_step]['title']?.toString() ?? 'Product details';
    }
    return 'Variants';
  }

  String? get _selectedCategoryName {
    for (final category in _categories) {
      if (category['_id']?.toString() == _categoryId) {
        return category['name']?.toString();
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_isEdit ? 'Edit product' : 'New product'),
            if (_selectedCategoryName != null)
              Text(
                _selectedCategoryName!,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _categories.isEmpty
          ? LoadError(message: _error!, onRetry: _load)
          : Form(
              key: _formKey,
              child: Column(
                children: [
                  if (_error != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colorScheme.onErrorContainer),
                      ),
                    ),
                  _categorySelectorRow(),
                  if (_stepCount > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Step ${_step + 1} of $_stepCount · $_stepTitle',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              if (_stepStatusLabel != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    _stepStatusLabel!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: (_step + 1) / _stepCount,
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: _loadingAttributes
                        ? const Center(child: CircularProgressIndicator())
                        : _stepCount == 0
                        ? ListView(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            children: [
                              EmptyState(
                                icon: Icons.tune_rounded,
                                title: 'No category properties',
                                message: _sets.isEmpty
                                    ? 'This category has no configured product attributes yet.'
                                    : 'This category has no shared product properties to create. Offer-only properties are managed by stores.',
                              ),
                              if (_error != null)
                                Center(
                                  child: TextButton.icon(
                                    onPressed: () =>
                                        _loadAttributeSets(_categoryId!),
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text(
                                      'Retry loading properties',
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : _step < _attributeSteps.length
                        ? _attributeSetStep(_attributeSteps[_step])
                        : _variantsStep(),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : _step == 0
                    ? () => Navigator.of(context).pop(false)
                    : () => setState(() => _step--),
                icon: Icon(
                  _step == 0 ? Icons.close_rounded : Icons.arrow_back_rounded,
                ),
                label: Text(_step == 0 ? 'Cancel' : 'Back'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _saving || _loadingAttributes || _stepCount == 0
                    ? null
                    : _step < _stepCount - 1
                    ? _next
                    : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _step < _stepCount - 1
                            ? Icons.arrow_forward_rounded
                            : Icons.check_rounded,
                      ),
                label: Text(
                  _saving
                      ? 'Saving…'
                      : _step < _stepCount - 1
                      ? 'Continue'
                      : _isEdit
                      ? 'Save changes'
                      : 'Create product',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attributeSetStep(Map<String, dynamic> set) {
    final groups = _maps(set['groups']);
    final visibleFields = _fieldsForSet(set);
    final visibleCount = visibleFields.length;
    final requiredFields = visibleFields.where((field) {
      if (field['isRequired'] != true) return false;
      if (_hasVariants &&
          _variantFields.any(
            (variantField) => _code(variantField) == _code(field),
          )) {
        return false;
      }
      return true;
    }).toList();
    final filledRequired = requiredFields
        .where((field) => !_empty(_values[_code(field)]))
        .length;
    final missingRequired = requiredFields
        .where((field) => _empty(_values[_code(field)]))
        .map((field) => field['name'] ?? field['code'])
        .toList();
    return ListView(
      key: ValueKey('attribute-set-${set['_id'] ?? set['id']}'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (_hasVariants)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Variant-specific fields are collected in the Variants step.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (requiredFields.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$filledRequired/${requiredFields.length} required fields filled',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (missingRequired.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Missing: ${missingRequired.take(4).join(', ')}'
                      '${missingRequired.length > 4 ? '…' : ''}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        for (final group in groups) _renderGroup(group, variants: false),
        if (visibleCount == 0)
          const EmptyState(
            icon: Icons.checklist_rounded,
            title: 'No shared fields in this step',
            message: 'This set contains only variant or store offer fields.',
          ),
      ],
    );
  }

  Widget _renderGroup(
    Map<String, dynamic> group, {
    required bool variants,
    Map<String, dynamic>? row,
    String? rowKey,
  }) {
    final fields = _fieldsForGroup(group, variants: variants);
    final children = _maps(group['children']);
    final renderedChildren = children
        .map(
          (child) =>
              _renderGroup(child, variants: variants, row: row, rowKey: rowKey),
        )
        .toList();
    if (fields.isEmpty && renderedChildren.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              group['name']?.toString() ?? 'Product details',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if ((group['description']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
                child: Text(
                  group['description'].toString(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 10),
            for (final field in fields) ...[
              _fieldInput(field, row: row, rowKey: rowKey),
              const SizedBox(height: 12),
            ],
            for (final child in renderedChildren) child,
          ],
        ),
      ),
    );
  }

  Widget _fieldInput(
    Map<String, dynamic> field, {
    Map<String, dynamic>? row,
    String? rowKey,
  }) {
    final code = _code(field);
    final groupCode = field['_groupCode']?.toString().toLowerCase() ?? '';
    if (code.toLowerCase() == 'hasvariants') {
      return SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        value: _hasVariants,
        onChanged: _saving ? null : _setHasVariantsFromSchema,
        title: Text(field['name']?.toString() ?? 'Has variants'),
        subtitle: const Text(
          'Toggle to define the category-configured variant attributes.',
        ),
      );
    }
    if (groupCode == 'productcode' && code.toLowerCase() == 'value') {
      final codeType = (row?['type'] ?? _values['type'] ?? '')
          .toString()
          .toUpperCase();
      final numeric = ['EAN', 'UPC', 'ISBN'].contains(codeType);
      return TextFormField(
        key: ValueKey('product-code-value-$codeType-${rowKey ?? 'product'}'),
        initialValue: (row?['value'] ?? _values['value'])?.toString() ?? '',
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText:
              '${field['name'] ?? 'Code Value'}${field['isRequired'] == true ? ' *' : ''}',
          helperText: codeType.isEmpty
              ? 'Choose a code type first.'
              : numeric
              ? 'Digits only, validated for $codeType.'
              : 'Enter the $codeType code.',
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (field['isRequired'] == true && text.isEmpty) {
            return '${field['name'] ?? 'Code Value'} is required.';
          }
          if (text.isNotEmpty && codeType.isNotEmpty) {
            if (numeric && !_isValidBarcode(text, codeType)) {
              return 'Enter a valid $codeType barcode.';
            }
          }
          return null;
        },
        onChanged: (value) => _changeValue(_code(field), value, row: row),
      );
    }
    final value = row == null
        ? _values[code] ?? _values[field['code']]
        : row[code] ?? row[field['code']];
    return CategoryFieldInput(
      key: ValueKey('${_categoryId ?? 'none'}-${rowKey ?? 'product'}-$code'),
      session: widget.session,
      field: {...field, 'code': code},
      value: value,
      brands: _brands,
      carriers: _carriers,
      categories: _categories,
      units: _units,
      instanceId: _uploadInstanceId,
      relationshipOptions: _relationshipOptions,
      sellerMode: _isSeller,
      onChanged: (next) => _changeValue(code, next, row: row),
    );
  }

  List<dynamic> get _relationshipOptions {
    for (final field in _allFields) {
      if (_code(field).toLowerCase() == 'relationshiptype' ||
          _code(field).toLowerCase() == 'relationtype') {
        final options = field['options'] ?? field['values'] ?? field['choices'];
        return options is List ? options : const <dynamic>[];
      }
    }
    return const <dynamic>[];
  }

  Widget _variantsStep() {
    final combinations = _combinations();
    final requiredVariantFields = _variantFields.where((field) {
      if (field['isRequired'] != true) return false;
      return !_variantAxes.any((axis) => _code(axis) == _code(field));
    }).toList();
    var completeRows = 0;
    final missingAll = <String>[];
    for (final combination in combinations) {
      final row = _variantDraft(combination);
      var rowComplete = true;
      for (final field in requiredVariantFields) {
        if (_empty(row[_code(field)])) {
          rowComplete = false;
          final label = (field['name'] ?? field['code']).toString();
          if (!missingAll.contains(label)) missingAll.add(label);
        }
      }
      if (rowComplete) completeRows++;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (_availableVariantAxes.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Variant themes',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Choose the attributes flagged as variant themes in the category, then enter their values to generate combinations.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final axis in _availableVariantAxes)
                        FilterChip(
                          label: Text(
                            axis['name']?.toString() ?? _code(axis),
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: _selectedThemeCodes.contains(_code(axis)),
                          onSelected: _saving
                              ? null
                              : (selected) =>
                                    _toggleTheme(_code(axis), selected),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme values',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  'Enter at least one value for each selected theme. Combinations are generated from these values.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                if (_availableVariantAxes.isEmpty)
                  Text(
                    'This category has no attributes flagged as variant themes. One variant row will be created with the forced variant fields.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else if (_variantAxes.isEmpty)
                  Text(
                    'Select at least one variant theme above to choose its values.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  for (final axis in _variantAxes) _axisSelector(axis),
              ],
            ),
          ),
        ),
        if (requiredVariantFields.isNotEmpty && combinations.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$completeRows/${combinations.length} variants complete',
                  style: TextStyle(
                    color: Colors.blueGrey.shade600,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (missingAll.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Missing: ${missingAll.take(4).join(', ')}'
                      '${missingAll.length > 4 ? '…' : ''}',
                      style: TextStyle(
                        color: Colors.blueGrey.shade500,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (combinations.length > 1 &&
            _variantFields.any((field) => field['isVariant'] != true))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _copyFirstVariantFields(combinations),
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: Text(
                'Copy first variant fields to all (${combinations.length})',
              ),
            ),
          ),
        if (combinations.length >= 100)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Showing the first 100 combinations. Reduce the selected options if more are needed.',
              style: TextStyle(color: Colors.deepOrange),
            ),
          ),
        if (combinations.isEmpty)
          EmptyState(
            icon: Icons.view_module_outlined,
            title: _availableVariantAxes.isNotEmpty && _variantAxes.isEmpty
                ? 'Select variant themes'
                : 'Choose variant values',
            message: _availableVariantAxes.isNotEmpty && _variantAxes.isEmpty
                ? 'Select at least one variant theme above, then enter its values to generate the variant rows.'
                : 'Enter at least one value for each selected variant theme to build the variant rows.',
          ),
        for (var index = 0; index < combinations.length; index++)
          _variantCard(combinations[index], index),
      ],
    );
  }

  Widget _axisSelector(Map<String, dynamic> axis) {
    final code = _code(axis);
    final options = axis['options'] is List
        ? (axis['options'] as List).map((value) => value.toString()).toList()
        : <String>[];
    final selected = _axisValues[code] ?? <String>[];
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextFormField(
          initialValue: selected.join(', '),
          decoration: InputDecoration(
            labelText: '${axis['name'] ?? axis['code']} values',
            hintText: 'Separate values with commas',
            border: const OutlineInputBorder(),
          ),
          onChanged: (raw) => setState(
            () => _axisValues[code] = raw
                .split(',')
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toSet()
                .toList(),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${axis['name'] ?? axis['code']}${axis['isRequired'] == true ? ' *' : ''}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              for (final option in options)
                FilterChip(
                  label: Text(option),
                  selected: selected.contains(option),
                  onSelected: (checked) => setState(() {
                    final next = selected.toSet();
                    if (checked) {
                      next.add(option);
                    } else {
                      next.remove(option);
                    }
                    _axisValues[code] = next.toList();
                  }),
                ),
              for (final customValue in selected.where(
                (value) => !options.contains(value),
              ))
                InputChip(
                  label: Text(customValue),
                  onDeleted: () => setState(
                    () => _axisValues[code] = selected
                        .where((value) => value != customValue)
                        .toList(),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add value'),
                onPressed: () =>
                    _addAxisValue(code, axis['name']?.toString() ?? code),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addAxisValue(String code, String label) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Add $label value'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Value'),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    setState(() {
      final next = List<String>.from(_axisValues[code] ?? const <String>[]);
      if (!next.contains(trimmed)) next.add(trimmed);
      _axisValues[code] = next;
    });
  }

  void _copyFirstVariantFields(List<Map<String, String>> combinations) {
    final editable = _variantFields
        .where((field) => field['isVariant'] != true)
        .toList();
    if (combinations.length < 2 || editable.isEmpty) return;
    final first = _variantDraft(combinations.first);
    setState(() {
      for (final combination in combinations.skip(1)) {
        final row = _variantDraft(combination);
        for (final field in editable) {
          final code = _code(field);
          row[code] = first[code];
        }
      }
    });
    _message(
      'Copied the first variant to ${combinations.length - 1} variants.',
    );
  }

  Widget _variantCard(Map<String, String> combination, int index) {
    final row = _variantDraft(combination);
    final key = _variantAxes.isEmpty ? '__single__' : _variantKey(combination);
    final title = combination.entries
        .map((entry) {
          final field = _variantAxes.firstWhere(
            (axis) => _code(axis) == entry.key,
            orElse: () => const {},
          );
          return '${field['name'] ?? entry.key}: ${entry.value}';
        })
        .join(' - ');
    final selectedCodes = _selectedRowVariantFieldCodes(key, row);
    final selectedFields = _candidateVariantAttributeFields
        .where((field) => selectedCodes.contains(_code(field)))
        .toList();
    final availableFields = _candidateVariantAttributeFields
        .where((field) => !selectedCodes.contains(_code(field)))
        .toList();
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.isEmpty ? 'Variant ${index + 1}' : title,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (_forcedVariantFields.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final field in _forcedVariantFields) ...[
                _fieldInput(field, row: row, rowKey: key),
                const SizedBox(height: 10),
              ],
            ],
            if (_candidateVariantAttributeFields.isNotEmpty) ...[
              const SizedBox(height: 2),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Variant attributes',
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Add the attributes you want to fill for this variant.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final field in selectedFields)
                          InputChip(
                            label: Text(
                              '${field['name'] ?? _code(field)}${field['isRequired'] == true ? ' (required)' : ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            onDeleted: field['isRequired'] == true
                                ? null
                                : () => _removeRowVariantField(
                                    key,
                                    row,
                                    _code(field),
                                  ),
                          ),
                        for (final field in availableFields)
                          ActionChip(
                            avatar: const Icon(Icons.add_rounded, size: 15),
                            label: Text(
                              field['name']?.toString() ?? _code(field),
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: () =>
                                _addRowVariantField(key, _code(field)),
                          ),
                      ],
                    ),
                    if (selectedFields.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      for (final field in selectedFields) ...[
                        _fieldInput(field, row: row, rowKey: key),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CategoryFieldInput extends StatefulWidget {
  const CategoryFieldInput({
    super.key,
    required this.session,
    required this.field,
    required this.value,
    required this.brands,
    required this.carriers,
    required this.categories,
    required this.units,
    required this.instanceId,
    this.relationshipOptions = const [],
    this.sellerMode = false,
    required this.onChanged,
  });

  final AdminSession session;
  final Map<String, dynamic> field;
  final dynamic value;
  final List<Map<String, dynamic>> brands;
  final List<Map<String, dynamic>> carriers;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> units;
  final String instanceId;
  final List<dynamic> relationshipOptions;
  final bool sellerMode;
  final ValueChanged<dynamic> onChanged;

  @override
  State<CategoryFieldInput> createState() => _CategoryFieldInputState();
}

class _CategoryFieldInputState extends State<CategoryFieldInput> {
  final _imagePicker = ImagePicker();
  bool _uploading = false;
  String? _uploadError;

  String get _code => widget.field['code']?.toString() ?? '';
  String get _type => widget.field['type']?.toString().toLowerCase() ?? 'text';
  bool get _isCategoryField =>
      _type == 'category' ||
      const {'category', 'categoryid'}.contains(_code.toLowerCase());
  String get _name => widget.field['name']?.toString() ?? _code;
  bool get _required => widget.field['isRequired'] == true;
  bool get _highlight => widget.field['isHighlight'] == true;
  bool get _isRichTextField =>
      _code.toLowerCase() == 'description' || _type == 'richtext';
  List<String> get _options => widget.field['options'] is List
      ? (widget.field['options'] as List)
            .map((value) => value.toString())
            .toList()
      : <String>[];

  String _id(dynamic value) {
    if (value is Map) {
      final map = asJsonMap(value);
      for (final key in const ['_id', 'id', 'value', 'categoryId', r'$oid']) {
        final nested = map[key];
        if (nested == null || identical(nested, value)) continue;
        final id = _id(nested);
        if (id.isNotEmpty) return id;
      }
      return '';
    }
    return value?.toString() ?? '';
  }

  List<String> _stringList(dynamic value) => value is List
      ? value.map((item) => item.toString()).toList()
      : value == null || value.toString().isEmpty
      ? <String>[]
      : [value.toString()];

  @override
  Widget build(BuildContext context) {
    final raw = widget.value;
    if (_isRichTextField) {
      return RichTextEditor(
        html: raw?.toString() ?? '',
        onChanged: widget.onChanged,
        label: _name,
        required: _required,
        hint: 'Write the ${_name.toLowerCase()}…',
      );
    }
    if (_code == 'images') return _imagesField();
    if (_type == 'file') return _fileField(raw);
    if (_code == 'relatedProducts') return _relatedProductsField();
    if (_isCategoryField) return _categoryReadOnlyField(raw);
    if (_code.toLowerCase() == 'tags' &&
        _type != 'multi-select' &&
        _type != 'checkbox') {
      return TextFormField(
        initialValue: _stringList(raw).join(', '),
        decoration: _decoration(
          '$_name${_required ? ' *' : ''}',
          hint: 'Separate tags with commas',
        ),
        validator: _required
            ? (value) =>
                  (value?.trim().isEmpty ?? true) ? '$_name is required.' : null
            : null,
        onChanged: (text) => widget.onChanged(
          text
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toSet()
              .toList(),
        ),
      );
    }

    switch (_type) {
      case 'textarea':
      case 'longtext':
      case 'richtext':
        return TextFormField(
          initialValue: raw?.toString() ?? '',
          minLines: 3,
          maxLines: 7,
          decoration: _decoration('$_name${_required ? ' *' : ''}'),
          validator: _required
              ? (value) => (value?.trim().isEmpty ?? true)
                    ? '$_name is required.'
                    : null
              : null,
          onChanged: widget.onChanged,
        );
      case 'number':
        final unitValue = raw is Map
            ? asJsonMap(raw)
            : const <String, dynamic>{};
        final actualValue = raw is Map ? unitValue['value'] : raw;
        final unitFamily = asJsonMap(widget.field['unitFamily']);
        final familyId = unitFamily['id']?.toString();
        final units = widget.units.where((unit) {
          final family = unit['unitFamily'];
          return familyId == null || _id(family) == familyId;
        }).toList();
        final unitSymbols = units
            .map((unit) => unit['symbol']?.toString() ?? '')
            .where((symbol) => symbol.isNotEmpty)
            .toList();
        final baseSymbol = units
            .where((unit) => unit['isBaseUnit'] == true)
            .map((unit) => unit['symbol']?.toString() ?? '')
            .where((symbol) => symbol.isNotEmpty)
            .firstOrNull;
        final unitHelper = unitSymbols.isEmpty
            ? null
            : 'Units: ${unitSymbols.join(', ')}${baseSymbol == null ? '' : ' · base $baseSymbol'}';
        final rawUnit = unitValue['unit']?.toString();
        final selectedUnit = unitSymbols.contains(rawUnit) ? rawUnit : null;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                initialValue: actualValue?.toString() ?? '',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(
                  '$_name${_required ? ' *' : ''}',
                  helper: unitHelper,
                ),
                validator: _required
                    ? (value) => (value?.trim().isEmpty ?? true)
                          ? '$_name is required.'
                          : null
                    : null,
                onChanged: (text) {
                  final number = num.tryParse(text);
                  if (number == null) {
                    widget.onChanged(text.isEmpty ? '' : raw);
                    return;
                  }
                  widget.onChanged(
                    familyId != null && unitValue['unit'] != null
                        ? {'value': number, 'unit': unitValue['unit']}
                        : number,
                  );
                },
              ),
            ),
            if (familyId != null && unitSymbols.isNotEmpty) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  initialValue: selectedUnit,
                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    border: OutlineInputBorder(),
                  ),
                  items: unitSymbols
                      .map(
                        (symbol) => DropdownMenuItem(
                          value: symbol,
                          child: Text(symbol),
                        ),
                      )
                      .toList(),
                  onChanged: (unit) {
                    if (unit != null) {
                      widget.onChanged({
                        'value': actualValue ?? '',
                        'unit': unit,
                      });
                    }
                  },
                ),
              ),
            ],
          ],
        );
      case 'boolean':
        return SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: raw == true || raw?.toString() == 'true',
          title: Text(_name),
          subtitle: _required ? const Text('Required') : null,
          onChanged: widget.onChanged,
        );
      case 'select':
        return _selectField(raw);
      case 'multi-select':
      case 'checkbox':
        if (_options.isEmpty) {
          return TextFormField(
            initialValue: _stringList(raw).join(', '),
            decoration: _decoration(
              '$_name${_required ? ' *' : ''}',
              hint: 'Separate values with commas',
            ),
            validator: _required
                ? (value) => (value?.trim().isEmpty ?? true)
                      ? '$_name is required.'
                      : null
                : null,
            onChanged: (text) => widget.onChanged(
              text
                  .split(',')
                  .map((item) => item.trim())
                  .where((item) => item.isNotEmpty)
                  .toSet()
                  .toList(),
            ),
          );
        }
        return _multiChoice(raw);
      case 'radio':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$_name${_required ? ' *' : ''}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final option in _options)
                  ChoiceChip(
                    label: Text(option),
                    selected: raw?.toString() == option,
                    onSelected: (selected) {
                      if (selected) widget.onChanged(option);
                    },
                  ),
              ],
            ),
            if (_options.isEmpty)
              TextFormField(
                initialValue: raw?.toString() ?? '',
                decoration: _decoration('Enter $_name'),
                onChanged: widget.onChanged,
              ),
          ],
        );
      case 'date':
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final initial =
                DateTime.tryParse(raw?.toString() ?? '') ?? DateTime.now();
            final selected = await showDatePicker(
              context: context,
              initialDate: initial,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
            );
            if (selected != null) {
              widget.onChanged(
                '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}',
              );
            }
          },
          child: InputDecorator(
            decoration: _decoration('$_name${_required ? ' *' : ''}'),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    raw?.toString().isNotEmpty == true
                        ? raw.toString()
                        : 'Choose a date',
                  ),
                ),
                if (raw?.toString().isNotEmpty == true)
                  TextButton(
                    onPressed: () => widget.onChanged(''),
                    child: const Text('Clear'),
                  ),
                const Icon(Icons.calendar_month_outlined),
              ],
            ),
          ),
        );
      case 'color':
        return _colorField(raw);
      case 'url':
      case 'text':
      default:
        if (_code == 'brand') return _selectField(raw, options: widget.brands);
        if (_code == 'carrier') {
          return _selectField(raw, options: widget.carriers);
        }
        return TextFormField(
          initialValue: raw?.toString() ?? '',
          decoration: _decoration(
            '$_name${_required ? ' *' : ''}',
            hint: _type == 'url' ? 'https://' : null,
          ),
          keyboardType: _type == 'url' ? TextInputType.url : TextInputType.text,
          validator: (value) {
            final text = value?.trim() ?? '';
            if (_required && text.isEmpty) return '$_name is required.';
            if (text.isNotEmpty &&
                _type == 'url' &&
                !text.startsWith('http://') &&
                !text.startsWith('https://')) {
              return 'Enter a full URL starting with http(s)://';
            }
            return null;
          },
          onChanged: widget.onChanged,
        );
    }
  }

  Widget _categoryReadOnlyField(dynamic raw) {
    final id = _id(raw);
    String? name;
    for (final category in widget.categories) {
      if (_id(category) == id) {
        name = category['name']?.toString();
        break;
      }
    }
    if (name == null || name.isEmpty) {
      name = raw is Map
          ? (raw['name'] ?? raw['label'])?.toString()
          : raw?.toString();
    }
    return InputDecorator(
      decoration: _decoration('$_name${_required ? ' *' : ''}'),
      child: Text(
        (name == null || name.isEmpty) ? '—' : name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  InputDecoration _decoration(String label, {String? hint, String? helper}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        helperText:
            helper ?? (_highlight ? 'Highlighted storefront attribute' : null),
        helperMaxLines: 2,
        border: const OutlineInputBorder(),
        isDense: true,
      );

  Widget _fileField(dynamic raw) {
    return TextFormField(
      initialValue: raw?.toString() ?? '',
      keyboardType: TextInputType.url,
      decoration: _decoration(
        '$_name${_required ? ' *' : ''}',
        hint: 'https://…',
        helper: 'Paste a link to the file (image, PDF, document).',
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (_required && text.isEmpty) return '$_name is required.';
        if (text.isNotEmpty &&
            !text.startsWith('http://') &&
            !text.startsWith('https://')) {
          return 'Enter a full URL starting with http(s)://';
        }
        return null;
      },
      onChanged: (text) => widget.onChanged(text.trim()),
    );
  }

  static const _colorPresets = [
    '#000000',
    '#FFFFFF',
    '#B42318',
    '#F4B740',
    '#137A49',
    '#1D4ED8',
    '#7C3AED',
    '#DB2777',
    '#6B7280',
    '#8B5E3C',
  ];

  Color? _parseColor(String raw) {
    var value = raw.trim().replaceFirst('#', '');
    if (value.length == 3) {
      value = value.split('').map((char) => '$char$char').join();
    }
    if (value.length != 6) return null;
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? null : Color(0xFF000000 | parsed);
  }

  Widget _colorField(dynamic raw) {
    final value = raw?.toString() ?? '';
    final preview = _parseColor(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: ValueKey('color-${widget.instanceId}-$value'),
          initialValue: value,
          decoration:
              _decoration(
                '$_name${_required ? ' *' : ''}',
                hint: '#RRGGBB',
              ).copyWith(
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: preview ?? Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: preview == null
                        ? const Icon(Icons.palette_outlined, size: 14)
                        : null,
                  ),
                ),
              ),
          validator: (input) {
            final text = input?.trim() ?? '';
            if (_required && text.isEmpty) return '$_name is required.';
            if (text.isNotEmpty && _parseColor(text) == null) {
              return 'Enter a hex colour like #FF8800.';
            }
            return null;
          },
          onChanged: (text) => widget.onChanged(text.trim()),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final preset in _colorPresets)
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => widget.onChanged(preset),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: _parseColor(preset),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: value.toUpperCase() == preset
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      width: value.toUpperCase() == preset ? 2.5 : 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _selectField(
    dynamic raw, {
    List<dynamic>? options,
    bool categoryFallback = false,
  }) {
    final code = _code.toLowerCase();
    final source =
        options ??
        (categoryFallback
            ? widget.categories
            : code == 'brand'
            ? widget.brands
            : code == 'carrier'
            ? widget.carriers
            : _options);
    final rows = source
        .map((option) {
          if (option is Map) {
            final item = asJsonMap(option);
            final id = _id(item);
            final depth = source == widget.categories ? _categoryDepth(id) : 0;
            return (
              id: id,
              label:
                  '${List.filled(depth, '— ').join()}${item['name']?.toString() ?? 'Option'}',
            );
          }
          return (id: option.toString(), label: option.toString());
        })
        .where((option) => option.id.isNotEmpty)
        .toList();
    final selectedId = _id(raw);
    final hasSelectedValue = rows.any((option) => option.id == selectedId);
    final directLabel = raw is Map
        ? (raw['name'] ?? raw['label'] ?? raw['title'] ?? raw['displayName'])
              ?.toString()
        : null;
    final validValue = hasSelectedValue
        ? selectedId
        : categoryFallback && selectedId.isNotEmpty
        ? selectedId
        : null;
    if (!hasSelectedValue && categoryFallback && selectedId.isNotEmpty) {
      rows.insert(0, (
        id: selectedId,
        label: directLabel?.isNotEmpty == true
            ? directLabel!
            : 'Selected category',
      ));
    }
    return DropdownButtonFormField<String>(
      initialValue: validValue,
      decoration: _decoration('$_name${_required ? ' *' : ''}'),
      items: rows
          .map(
            (option) => DropdownMenuItem(
              value: option.id,
              child: Text(option.label, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      validator: _required
          ? (value) => (value?.isEmpty ?? true) ? '$_name is required.' : null
          : null,
      onChanged: widget.onChanged,
    );
  }

  int _categoryDepth(String id) {
    final byId = {
      for (final category in widget.categories)
        if (_id(category).isNotEmpty) _id(category): category,
    };
    var depth = 0;
    var current = byId[id];
    final seen = <String>{id};
    while (current != null) {
      final parentId =
          (current['parentId'] ?? current['parent_id'])?.toString() ?? '';
      if (parentId.isEmpty || !seen.add(parentId)) break;
      depth++;
      current = byId[parentId];
    }
    return depth;
  }

  Widget _multiChoice(dynamic raw) {
    final selected = _stringList(raw).toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$_name${_required ? ' *' : ''}',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 7,
          runSpacing: 4,
          children: [
            for (final option in _options)
              FilterChip(
                label: Text(option),
                selected: selected.contains(option),
                onSelected: (checked) {
                  final next = selected.toSet();
                  if (checked) {
                    next.add(option);
                  } else {
                    next.remove(option);
                  }
                  widget.onChanged(next.toList());
                },
              ),
          ],
        ),
        if (_required && selected.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Select at least one value.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _imagesField() {
    final images = _stringList(widget.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$_name${_required ? ' *' : ''}',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var index = 0; index < images.length; index++)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      images[index],
                      width: 82,
                      height: 82,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 82,
                        height: 82,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton.filledTonal(
                      onPressed: () {
                        final next = [...images]..removeAt(index);
                        widget.onChanged(next);
                      },
                      icon: const Icon(Icons.close_rounded, size: 16),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: _uploading ? null : _pickAndUpload,
              icon: _uploading
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_uploading ? 'Uploading…' : 'Add image'),
            ),
          ],
        ),
        if (_uploadError != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              _uploadError!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
        if (_required && images.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              'Add at least one image.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickAndUpload() async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2200,
        maxHeight: 2200,
      );
      if (file == null || !mounted) return;
      setState(() {
        _uploading = true;
        _uploadError = null;
      });
      final result = asJsonMap(
        await widget.session.api.uploadFile(
          await file.readAsBytes(),
          filename: file.name,
          instanceId: widget.instanceId,
          subfolder: 'products',
        ),
      );
      if (!mounted) return;
      final url = result['url']?.toString() ?? '';
      if (url.isEmpty) {
        throw const ApiException(
          'Upload response did not include an image URL.',
        );
      }
      widget.onChanged([..._stringList(widget.value), url]);
    } on ApiException catch (error) {
      if (mounted) setState(() => _uploadError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _uploadError = 'Could not upload this image.');
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _relatedProductsField() => _RelatedProductInput(
    session: widget.session,
    value: widget.value,
    label: _name,
    relationshipOptions: widget.relationshipOptions,
    sellerMode: widget.sellerMode,
    onChanged: widget.onChanged,
  );
}

class _RelatedProductInput extends StatefulWidget {
  const _RelatedProductInput({
    required this.session,
    required this.value,
    required this.label,
    required this.relationshipOptions,
    this.sellerMode = false,
    required this.onChanged,
  });
  final AdminSession session;
  final dynamic value;
  final String label;
  final List<dynamic> relationshipOptions;
  final bool sellerMode;
  final ValueChanged<dynamic> onChanged;

  @override
  State<_RelatedProductInput> createState() => _RelatedProductInputState();
}

class _RelatedProductInputState extends State<_RelatedProductInput> {
  List<(String, String)> get _typeOptions => widget.relationshipOptions
      .map((raw) {
        if (raw is Map) {
          final option = asJsonMap(raw);
          final value =
              (option['value'] ??
                      option['_id'] ??
                      option['id'] ??
                      option['code'] ??
                      option['name'] ??
                      option['label'] ??
                      '')
                  .toString();
          final label =
              (option['label'] ??
                      option['name'] ??
                      option['value'] ??
                      option['code'] ??
                      value)
                  .toString();
          return (value, label);
        }
        final text = raw?.toString() ?? '';
        return (text, text);
      })
      .where((option) => option.$1.isNotEmpty)
      .toList();

  String _extractId(dynamic value) {
    if (value is! Map) return value?.toString() ?? '';
    final map = asJsonMap(value);
    final nested = map['product'] ?? map['productId'] ?? map['product_id'];
    if (nested is Map) {
      return (nested['_id'] ?? nested['id'] ?? '').toString();
    }
    return (nested ?? map['id'] ?? map['_id'] ?? '').toString();
  }

  List<Map<String, dynamic>> get _selected => widget.value is List
      ? (widget.value as List)
            .map((value) {
              final item = asJsonMap(value);
              final product =
                  item['product'] ??
                  item['productId'] ??
                  item['product_id'] ??
                  item['id'] ??
                  item['_id'] ??
                  value;
              final ref = asJsonMap(product);
              return {
                'id': _extractId(product),
                'name':
                    ref['name']?.toString() ??
                    item['name']?.toString() ??
                    'Product',
                'relationshipType':
                    item['relationshipType'] ?? item['relationship_type'] ?? '',
              };
            })
            .where((item) => item['id']?.toString().isNotEmpty == true)
            .toList()
      : <Map<String, dynamic>>[];

  Future<void> _openPicker() async {
    final selected = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductPicker(
        session: widget.session,
        initial: _selected,
        relationshipOptions: _typeOptions,
        sellerMode: widget.sellerMode,
      ),
    );
    if (selected != null) widget.onChanged(selected);
  }

  void _changeRelationshipType(String id, String? value) {
    final updated = _selected
        .map(
          (item) => item['id'] == id
              ? {...item, 'relationshipType': value ?? ''}
              : item,
        )
        .toList();
    widget.onChanged(updated);
  }

  void _moveRelatedProduct(int index, int delta) {
    final next = [..._selected];
    final target = index + delta;
    if (target < 0 || target >= next.length) return;
    final current = next[index];
    next[index] = next[target];
    next[target] = current;
    widget.onChanged(next);
  }

  void _removeRelatedProduct(String id) {
    widget.onChanged(_selected.where((item) => item['id'] != id).toList());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      if (_selected.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Display order · ${_selected.length} selected',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      for (var index = 0; index < _selected.length; index++)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Row(
            children: [
              const Icon(Icons.inventory_2_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}. ${_selected[index]['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    if (_typeOptions.isEmpty)
                      TextFormField(
                        key: ValueKey(_selected[index]['id']),
                        initialValue:
                            _selected[index]['relationshipType']?.toString() ??
                            '',
                        decoration: const InputDecoration(
                          labelText: 'Relationship',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (value) => _changeRelationshipType(
                          _selected[index]['id'].toString(),
                          value,
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selected[index]['id']),
                        initialValue:
                            _typeOptions.any(
                              (option) =>
                                  option.$1 ==
                                  _selected[index]['relationshipType'],
                            )
                            ? _selected[index]['relationshipType']?.toString()
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Relationship',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: _typeOptions
                            .map(
                              (option) => DropdownMenuItem(
                                value: option.$1,
                                child: Text(
                                  option.$2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => _changeRelationshipType(
                          _selected[index]['id'].toString(),
                          value,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Move up',
                    visualDensity: VisualDensity.compact,
                    onPressed: index == 0
                        ? null
                        : () => _moveRelatedProduct(index, -1),
                    icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  ),
                  IconButton(
                    tooltip: 'Move down',
                    visualDensity: VisualDensity.compact,
                    onPressed: index == _selected.length - 1
                        ? null
                        : () => _moveRelatedProduct(index, 1),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _removeRelatedProduct(
                      _selected[index]['id'].toString(),
                    ),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      OutlinedButton.icon(
        onPressed: _openPicker,
        icon: const Icon(Icons.search_rounded),
        label: Text(_selected.isEmpty ? 'Choose products' : 'Edit selection'),
      ),
    ],
  );
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({
    required this.session,
    required this.initial,
    required this.relationshipOptions,
    this.sellerMode = false,
  });
  final AdminSession session;
  final List<Map<String, dynamic>> initial;
  final List<(String, String)> relationshipOptions;
  final bool sellerMode;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  late final Map<String, Map<String, dynamic>> _selected = {
    for (final item in widget.initial) item['id'].toString(): item,
  };
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final response = asJsonMap(
        await widget.session.api.get(
          widget.sellerMode
              ? '/api/sellers/me/catalog/picker'
              : '/api/products/picker',
          query: {'search': _search.text.trim(), 'limit': '50'},
        ),
      );
      if (mounted) {
        setState(
          () => _rows = response['data'] is List
              ? (response['data'] as List).map(asJsonMap).toList()
              : [],
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Search products',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _loading && _rows.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _rows.length,
                    itemBuilder: (context, index) {
                      final item = _rows[index];
                      final id = item['_id']?.toString() ?? '';
                      final isSelected = _selected.containsKey(id);
                      return CheckboxListTile(
                        value: isSelected,
                        title: Text(item['name']?.toString() ?? 'Product'),
                        subtitle: Text(
                          item['sku']?.toString() ?? formatMoney(item['price']),
                        ),
                        onChanged: (checked) => setState(() {
                          if (checked == true) {
                            _selected[id] = {
                              'id': id,
                              'name': item['name'] ?? 'Product',
                              'relationshipType':
                                  widget.relationshipOptions.isEmpty
                                  ? ''
                                  : widget.relationshipOptions.first.$1,
                            };
                          } else {
                            _selected.remove(id);
                          }
                        }),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () =>
                    Navigator.pop(context, _selected.values.toList()),
                child: Text('Use ${_selected.length} related products'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
