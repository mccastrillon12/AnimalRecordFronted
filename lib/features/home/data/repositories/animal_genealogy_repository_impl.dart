import 'dart:io';

import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/services/media_file_service.dart';
import 'package:animal_record/core/utils/animal_image_url.dart';
import 'package:animal_record/core/utils/string_formatters.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:dio/dio.dart';

class AnimalGenealogyRepositoryImpl implements AnimalGenealogyRepository {
  final ApiClient _api;
  final MediaFileService _media;

  const AnimalGenealogyRepositoryImpl(this._api, this._media);

  String _base(String animalId, [String? periodId]) => periodId == null
      ? '/animals/${Uri.encodeComponent(animalId)}/genealogy'
      : '/animal-ownership-history/${Uri.encodeComponent(periodId)}/genealogy';

  static const _requests = '/animal-genealogy/requests';

  GenealogyFamilyPartner? _familyPartner(Map<String, dynamic> item) {
    final partner = item['familyPartner'];
    if (partner is! Map ||
        partner['id'] is! String ||
        partner['name'] is! String) {
      return null;
    }
    return GenealogyFamilyPartner(
      id: partner['id'] as String,
      name: partner['name'] as String,
      createdAt: DateTime.tryParse(partner['createdAt'] as String? ?? ''),
    );
  }

  Future<List<Map<String, dynamic>>> _list(
    String path, {
    Map<String, String> query = const {},
    void Function(Object, StackTrace)? onError,
    void Function(Map<String, dynamic>)? onPage,
  }) async {
    final items = <Map<String, dynamic>>[];
    final seenCursors = <String>{};
    String? cursor;
    try {
      do {
        final response = await _api.get<Map<String, dynamic>>(
          path,
          queryParameters: {...query, if (cursor != null) 'cursor': cursor},
        );
        final data = response.data!;
        onPage?.call(data);
        items.addAll((data['items'] as List).cast<Map<String, dynamic>>());
        cursor = data['nextCursor'] as String?;
        if (cursor != null && !seenCursors.add(cursor)) {
          throw const FormatException('Invalid genealogy pagination');
        }
      } while (cursor != null && cursor.isNotEmpty);
    } catch (error, stackTrace) {
      if (onError == null) rethrow;
      onError(error, stackTrace);
    }
    return items;
  }

  @override
  Future<List<GenealogyRelative>> tree(
    String animalId, {
    String? periodId,
  }) async {
    return beginTreeRead()(animalId, periodId: periodId);
  }

  @override
  GenealogyTreeReader beginTreeRead({GenealogyReadError? onError}) {
    Future<List<Map<String, dynamic>>>? outgoing;
    return (String animalId, {String? periodId, bool registeredOnly = false}) {
      return _tree(
        animalId,
        periodId,
        registeredOnly,
        onError,
        periodId != null
            ? null
            : outgoing ??= _list(
                _requests,
                query: {'direction': 'OUTGOING'},
                onError: onError == null
                    ? null
                    : (_, _) =>
                          onError(animalId, GenealogySection.outgoingRequests),
              ),
      );
    };
  }

  Future<List<GenealogyRelative>> _tree(
    String animalId,
    String? periodId,
    bool registeredOnly,
    GenealogyReadError? onError,
    Future<List<Map<String, dynamic>>>? outgoing,
  ) async {
    final base = _base(animalId, periodId);
    final lists = await Future.wait([
      registeredOnly
          ? Future.value(<Map<String, dynamic>>[])
          : _list(
              base,
              onError: onError == null
                  ? null
                  : (_, _) =>
                        onError(animalId, GenealogySection.manualRelatives),
            ),
      _list(
        '$base/registered-links',
        onError: onError == null
            ? null
            : (_, _) => onError(animalId, GenealogySection.registeredLinks),
      ),
      if (outgoing != null) outgoing,
    ]);
    final links = lists[1];
    final firstParents = <GenealogyRelative>[];
    if (outgoing != null) {
      await Future.wait([
        for (final item in lists[2])
          if (item case {
            'status': 'PENDING',
            'source': {'animalId': final String sourceId},
            'familyChild': {'initiatedByChild': true},
          } when sourceId == animalId)
            _pendingFirstParent(item, links).then<void>(
              (parent) {
                if (parent != null) firstParents.add(parent);
              },
              onError: (Object error, StackTrace trace) {
                if (onError == null) Error.throwWithStackTrace(error, trace);
                onError(animalId, GenealogySection.outgoingRequests);
              },
            ),
      ]);
    }
    return [
      for (final item in lists[0]) _manual(item, animalId),
      for (final item in links) _registeredLink(item),
      for (final item in links)
        if (item['manualCoparent'] case {
          'id': final String id,
          'name': final String name,
        })
          GenealogyRelative(
            id: id,
            name: name,
            relationship: GenealogyRelationship.parent,
            isManual: true,
            readOnly: true,
          ),
      ...firstParents,
      if (outgoing != null)
        for (final item in lists[2])
          if (item case {
            'status': 'PENDING',
            'target': {'animalId': final String targetId},
            'familyPartner': {
              'initiatorAnimalId': final String initiatorId,
              'familyBranchId': final String branchId,
            },
          } when targetId == animalId && initiatorId == animalId)
            _member(
              item['source'] as Map<String, dynamic>,
              GenealogyRelationship.partner,
              branchId: branchId,
              requestId: item['id'] as String,
            )
          else if ((item['familyChild'] as Map?)?['initiatedByChild'] != true &&
              item['status'] == 'PENDING' &&
              ((item['source'] as Map)['animalId'] == animalId ||
                  item['familyChild'] != null &&
                      (item['target'] as Map)['animalId'] == animalId))
            if (item['familyChild'] case final Map<String, dynamic> child)
              _member(
                child['child'] as Map<String, dynamic>,
                GenealogyRelationship.child,
                branchId:
                    child['familyBranchId'] as String? ??
                    item['familyBranchId'] as String?,
                requestId: item['id'] as String,
              )
            else if (!links.any(
              (link) =>
                  link['relativeAnimalId'] ==
                      (item['target'] as Map)['animalId'] &&
                  _sameRelationship(link['relationship'], item['relationship']),
            ))
              _pendingLink(item),
    ];
  }

  Future<GenealogyRelative?> _pendingFirstParent(
    Map<String, dynamic> summary,
    List<Map<String, dynamic>> links,
  ) async {
    final id = summary['id'] as String;
    final detail = await _requestItem(id);
    final target = detail['target'] as Map<String, dynamic>;
    if (detail['status'] != 'PENDING' ||
        links.any(
          (link) =>
              link['relativeAnimalId'] == target['animalId'] &&
              GenealogyRelationship.parse(link['relationship']).isParent,
        )) {
      return null;
    }
    return _member(
      target,
      GenealogyRelationship.parent,
      branchId: (detail['familyChild'] as Map)['familyBranchId'] as String,
      requestId: id,
    );
  }

  bool _sameRelationship(Object? actual, Object? requested) {
    final link = GenealogyRelationship.parse(actual);
    final request = GenealogyRelationship.parse(requested);
    return link == request ||
        request == GenealogyRelationship.parent && link.isParent;
  }

  GenealogyRelative _manual(
    Map<String, dynamic> item,
    String animalId, {
    bool readOnly = false,
    String? photoUrl,
  }) => GenealogyRelative(
    id: item['id'] as String,
    name: item['name'] as String,
    relationship: GenealogyRelationship.parse(item['relationship']),
    anchorId: item['anchorId'] == animalId ? null : item['anchorId'] as String?,
    birthDate: _manualBirthDate(item),
    deathDate: DateTime.tryParse(item['deathDate'] as String? ?? ''),
    sex: item['sex'] as String?,
    isAlive: item['isAlive'] as bool?,
    tutorName: item['tutorName'] as String?,
    photoRevision: item['photoRevision']?.toString(),
    profilePictureUrl: photoUrl,
    treeAnimalId: item['treeAnimalId'] as String?,
    createdAt: DateTime.tryParse(item['createdAt'] as String? ?? ''),
    familyPartner: _familyPartner(item),
    familyPartnerId: item['familyPartnerId'] as String?,
    familyBranchId: item['familyBranchId'] as String?,
    approximateAgeMinMonths:
        (item['approximateAgeMinMonths'] ?? item['approximateAgeMonths'])
            as int?,
    approximateAgeMaxMonths:
        (item['approximateAgeMaxMonths'] ?? item['approximateAgeMonths'])
            as int?,
    isManual: true,
    readOnly: readOnly,
  );

  @override
  Future<void> updateManual(
    String treeAnimalId,
    String manualId,
    Map<String, Object?> changes,
  ) async {
    await _api.patch<dynamic>(
      '${_base(treeAnimalId)}/manual-relatives/${Uri.encodeComponent(manualId)}',
      data: changes,
    );
  }

  @override
  Future<ManualGenealogyDetails> manualDetails(
    String animalId,
    String manualId, {
    String? familyBranchId,
    String? connectedAnimalId,
    List<String> via = const [],
  }) async {
    final base = connectedAnimalId == null
        ? _base(animalId)
        : '${_base(animalId)}/connected/${Uri.encodeComponent(connectedAnimalId)}';
    final response = await _api.get<Map<String, dynamic>>(
      '$base/manual-relatives/${Uri.encodeComponent(manualId)}',
      queryParameters: {
        if (familyBranchId != null) 'familyBranchId': familyBranchId,
        if (via.isNotEmpty) 'via': via.join(','),
      },
    );
    final item = response.data!;
    if (item['id'] != manualId) {
      throw const FormatException('Invalid manual ID');
    }
    final photoUrl = validAnimalImageUrl(
      item['photoUrl'] as String?,
      allowInsecureHttp: false,
    );
    final expiresIn = item['photoExpiresIn'] as int?;
    return (
      relative: _manual(
        item,
        animalId,
        readOnly: item['readOnly'] != false || connectedAnimalId != null,
        photoUrl: photoUrl,
      ),
      photoValidity: photoUrl != null && expiresIn != null && expiresIn > 0
          ? Duration(seconds: expiresIn)
          : null,
    );
  }

  GenealogyRelative _registeredLink(
    Map<String, dynamic> item, {
    bool readOnly = false,
    Map<String, dynamic>? connectedAnimal,
    String? connectedId,
  }) {
    final animal = item['animal'] as Map? ?? item;
    final id =
        item['relativeAnimalId'] as String? ??
        (animal['animalId'] ?? (item['animal'] == null ? null : animal['id']))
            as String?;
    final details = {
      ...animal,
      if (id == connectedId && connectedAnimal != null) ...connectedAnimal,
    };
    return GenealogyRelative(
      id: item['id'] as String,
      relativeAnimalId: id,
      name:
          (item['animal'] as Map?)?['name'] as String? ??
          (item['animal'] as Map?)?['code'] as String? ??
          'Animal registrado',
      relationship: GenealogyRelationship.parse(item['relationship']),
      code: (item['animal'] as Map?)?['code'] as String?,
      createdAt: DateTime.tryParse(item['createdAt'] as String? ?? ''),
      familyPartner: _familyPartner(item),
      familyPartnerId: item['familyPartnerId'] as String?,
      familyBranchId: item['familyBranchId'] as String?,
      readOnly:
          readOnly || item['readOnly'] == true || details['readOnly'] == true,
      tutorName: details['ownerName'] as String?,
      sex: details['sex'] as String?,
      birthDate: _registeredBirthDate(details),
      deathDate: StringFormatters.parseCivilDate(
        details['deathDate'] as String?,
      ),
      isAlive: details['isAlive'] as bool?,
      approximateAgeMinMonths: details['approximateAgeMinMonths'] as int?,
      approximateAgeMaxMonths: details['approximateAgeMaxMonths'] as int?,
      profilePictureUrl: validAnimalImageUrl(
        details['profilePictureUrl'] as String?,
        allowInsecureHttp: false,
      ),
    );
  }

  GenealogyRelative _pendingLink(Map<String, dynamic> item) =>
      GenealogyRelative(
        id: item['id'] as String,
        relativeAnimalId: (item['target'] as Map)['animalId'] as String?,
        name: (item['target'] as Map)['name'] as String,
        code: (item['target'] as Map)['code'] as String?,
        birthDate: _registeredBirthDate(item['target'] as Map),
        approximateAgeMinMonths:
            (item['target'] as Map)['approximateAgeMinMonths'] as int?,
        approximateAgeMaxMonths:
            (item['target'] as Map)['approximateAgeMaxMonths'] as int?,
        sex: (item['target'] as Map)['sex'] as String?,
        profilePictureUrl: validAnimalImageUrl(
          (item['target'] as Map)['profilePictureUrl'] as String?,
          allowInsecureHttp: false,
        ),
        relationship: GenealogyRelationship.parse(item['relationship']),
        pending: true,
        createdAt: DateTime.tryParse(item['createdAt'] as String? ?? ''),
        familyPartner: _familyPartner(item),
        familyPartnerId: item['familyPartnerId'] as String?,
        familyBranchId:
            (item['familyPartner'] as Map?)?['familyBranchId'] as String? ??
            item['familyBranchId'] as String?,
      );

  GenealogyRelative _member(
    Map<String, dynamic> item,
    GenealogyRelationship relationship, {
    String? branchId,
    String? requestId,
    bool pending = false,
    bool readOnly = false,
    String? manualTreeAnimalId,
    Map<String, dynamic>? connectedAnimal,
    String? connectedId,
  }) {
    final id =
        item['id'] as String? ??
        item['animalId'] as String? ??
        item['candidateAnimalId'] as String?;
    final manual = item['type'] == 'MANUAL';
    final details = {
      ...item,
      ...?item['animal'] as Map?,
      ...?item['details'] as Map?,
      if (!manual && id == connectedId && connectedAnimal != null)
        ...connectedAnimal,
    };
    return GenealogyRelative(
      id: requestId ?? id ?? (throw const FormatException('Missing member ID')),
      memberId: id,
      relativeAnimalId: manual ? null : id,
      name:
          details['name'] as String? ??
          item['code'] as String? ??
          'Animal registrado',
      relationship: relationship,
      code: details['code'] as String?,
      isManual: manual,
      pending: pending || requestId != null,
      readOnly:
          readOnly || item['readOnly'] == true || details['readOnly'] == true,
      treeAnimalId:
          item['treeAnimalId'] as String? ??
          (manual ? manualTreeAnimalId : null),
      parentIds: (item['parentIds'] as List?)?.cast<String>(),
      familyBranchId: branchId,
      birthDate: manual
          ? _manualBirthDate(details)
          : _registeredBirthDate(details),
      deathDate: StringFormatters.parseCivilDate(
        details['deathDate'] as String?,
      ),
      sex: details['sex'] as String?,
      isAlive: details['isAlive'] as bool?,
      approximateAgeMinMonths:
          (details['approximateAgeMinMonths'] ??
                  details['approximateAgeMonths'])
              as int?,
      approximateAgeMaxMonths:
          (details['approximateAgeMaxMonths'] ??
                  details['approximateAgeMonths'])
              as int?,
      tutorName: manual
          ? details['tutorName'] as String?
          : details['ownerName'] as String?,
      photoRevision: details['photoRevision']?.toString(),
      profilePictureUrl: validAnimalImageUrl(
        details['profilePictureUrl'] as String?,
        allowInsecureHttp: false,
      ),
    );
  }

  GenealogyParentProcess? _parentProcess(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    return (
      id: value['id'] as String,
      status: value['status'] as String,
      children: [
        for (final child
            in (value['children'] as List).cast<Map<String, dynamic>>())
          (
            childId: child['childId'] as String,
            requestId: child['requestId'] as String,
            status: child['status'] as String,
          ),
      ],
    );
  }

  PersistentGenealogyBranch _branch(
    Map<String, dynamic> item, {
    bool readOnly = false,
    List<GenealogyRelative> pendingChildren = const [],
    Map<String, dynamic>? connectedAnimal,
    String? connectedId,
  }) {
    final id = item['id'] as String;
    final pending = item['pendingPartner'] as Map<String, dynamic>?;
    final process = _parentProcess(pending?['process']);
    final pendingRequestId = process?.id ?? pending?['requestId'] as String?;
    final partner = item['partner'] as Map<String, dynamic>?;
    final root = item['root'] as Map<String, dynamic>;
    final rootId = (root['id'] ?? root['animalId']) as String?;
    return PersistentGenealogyBranch(
      id: id,
      revision: item['revision'].toString(),
      allowsChildWrites: pending?['allowsChildWrites'] == true,
      pendingChildren: pendingChildren,
      pendingParentProcess: process,
      root: _member(
        root,
        GenealogyRelationship.partner,
        branchId: id,
        readOnly: readOnly,
        connectedAnimal: connectedAnimal,
        connectedId: connectedId,
      ),
      partner: partner != null
          ? _member(
              partner,
              GenealogyRelationship.partner,
              branchId: id,
              readOnly: readOnly,
              manualTreeAnimalId: rootId,
              connectedAnimal: connectedAnimal,
              connectedId: connectedId,
            )
          : null,
      pendingPartner: pending == null
          ? null
          : _member(
              (pending['candidate'] as Map<String, dynamic>?) ??
                  (pending['animal'] as Map<String, dynamic>?) ??
                  pending,
              GenealogyRelationship.partner,
              branchId: id,
              requestId: pendingRequestId,
              pending: true,
              readOnly: readOnly || pendingRequestId == null,
            ),
      partnershipEnded: item['partnershipEnded'] == true,
      confirmedPartnerRequestId: item['confirmedPartnerRequestId'] as String?,
      partnerInitiatorAnimalId:
          (item['partnerInitiatorAnimalId'] ?? partner?['initiatorAnimalId'])
              as String?,
      children: (item['children'] as List)
          .cast<Map<String, dynamic>>()
          .map(
            (child) => _member(
              child,
              GenealogyRelationship.child,
              branchId: id,
              readOnly: readOnly,
              manualTreeAnimalId: rootId,
              connectedAnimal: connectedAnimal,
              connectedId: connectedId,
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<PersistentGenealogyBranch>> familyBranches(
    String animalId, {
    String? periodId,
  }) async {
    Object? failure;
    StackTrace? failureTrace;
    final items = await _list(
      '${_base(animalId, periodId)}/family-branches',
      onError: (error, trace) {
        failure = error;
        failureTrace = trace;
      },
    );
    final branches = await Future.wait(
      items.map((item) async {
        final id = item['id'] as String;
        final members = [item['root'] as Map, item['partner'] as Map?];
        final pending =
            periodId == null &&
                members.any((member) => member?['id'] == animalId)
            ? await _pendingBranchChildren(id, (error, trace) {
                failure ??= error;
                failureTrace ??= trace;
              })
            : const <GenealogyRelative>[];
        return _branch(
          item,
          readOnly: periodId != null,
          pendingChildren: pending,
        );
      }),
    );
    if (failure case final error?) {
      if (branches.isEmpty) Error.throwWithStackTrace(error, failureTrace!);
      throw GenealogyBranchReadFailure(branches, error);
    }
    return branches;
  }

  Future<List<GenealogyRelative>> _pendingBranchChildren(
    String branchId,
    void Function(Object, StackTrace) onError,
  ) async {
    final lists = await Future.wait([
      for (final direction in ['OUTGOING', 'INCOMING'])
        _list(
          _requests,
          query: {
            'direction': direction,
            'status': 'PENDING',
            'familyBranchId': branchId,
          },
          onError: onError,
        ),
    ]);
    final children = <String, GenealogyRelative>{};
    for (final item in lists.expand((items) => items)) {
      if (item['status'] != 'PENDING') continue;
      final family = item['familyChild'] as Map<String, dynamic>?;
      if (family == null ||
          (family['familyBranchId'] ?? item['familyBranchId']) != branchId) {
        continue;
      }
      final requestId = item['id'] as String;
      children.putIfAbsent(
        requestId,
        () => _member(
          family['child'] as Map<String, dynamic>,
          GenealogyRelationship.child,
          branchId: branchId,
          requestId: requestId,
          readOnly: item['direction'] == 'INCOMING',
        ),
      );
    }
    return children.values.toList();
  }

  @override
  Future<GenealogyRelative> connectedDetail(
    String rootId,
    String relativeId, {
    List<String> via = const [],
  }) async {
    if (via.length > 3 ||
        {...via, rootId, relativeId}.length != via.length + 2) {
      throw ArgumentError.value(via, 'via');
    }
    ApiException? notFound;
    for (final section in [
      'family-branches',
      'registered-links',
      'manual-relatives',
    ]) {
      try {
        final response = await _api.get<Map<String, dynamic>>(
          '${_base(rootId)}/connected/${Uri.encodeComponent(relativeId)}',
          queryParameters: {
            'section': section,
            if (via.isNotEmpty) 'via': via.join(','),
          },
        );
        final animal = response.data?['animal'];
        if (animal is! Map<String, dynamic> ||
            (animal['id'] ?? animal['animalId']) != relativeId) {
          throw const FormatException('Invalid connected animal');
        }
        return _member(
          {...animal, 'id': relativeId},
          GenealogyRelationship.sibling,
          readOnly: true,
        );
      } on ApiException catch (error) {
        if (error.statusCode != 404) rethrow;
        notFound ??= error;
      }
    }
    throw notFound!;
  }

  @override
  Future<ConnectedGenealogy> connected(
    String rootId,
    String relativeId, {
    List<String> via = const [],
  }) async {
    if (via.length > 3 ||
        {...via, rootId, relativeId}.length != via.length + 2) {
      throw ArgumentError.value(via, 'via');
    }
    final path =
        '${_base(rootId)}/connected/${Uri.encodeComponent(relativeId)}';
    Map<String, dynamic>? profile;
    ApiException? denied;
    Future<List<Map<String, dynamic>>?> section(String name) async {
      try {
        return await _list(
          path,
          query: {'section': name, if (via.isNotEmpty) 'via': via.join(',')},
          onPage: (data) {
            if (data['animal'] case final Map<String, dynamic> animal) {
              profile = animal;
            }
          },
        );
      } on ApiException catch (error) {
        if (error.statusCode == 403 || error.statusCode == 404) {
          denied = error;
          return null;
        }
        rethrow;
      }
    }

    final sections = await Future.wait([
      section('manual-relatives'),
      section('registered-links'),
      section('family-branches'),
    ]);
    if (sections.every((section) => section == null)) throw denied!;
    return (
      relatives: [
        for (final item in sections[0] ?? const [])
          _manual(item, relativeId, readOnly: true),
        for (final item in sections[1] ?? const [])
          _registeredLink(
            item,
            readOnly: true,
            connectedAnimal: profile,
            connectedId: relativeId,
          ),
      ],
      branches: [
        for (final item in sections[2] ?? const [])
          _branch(
            item,
            readOnly: true,
            connectedAnimal: profile,
            connectedId: relativeId,
          ),
      ],
    );
  }

  @override
  Future<Set<String>> confirmedChildIds(String animalId) async {
    final links = await _list('${_base(animalId)}/registered-links');
    return {
      for (final link in links)
        if (link['relationship'] == 'CHILD')
          if (link['relativeAnimalId'] case final String id) id,
    };
  }

  @override
  Future<GenealogyCandidate?> findAnimal(String animalId, String code) async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '${_base(animalId)}/registered-animals',
        queryParameters: {'code': code},
      );
      return _candidate(response.data!);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<List<GenealogyCandidate>> suggestAnimals(
    String animalId,
    String query,
  ) async {
    final response = await _api.get<Map<String, dynamic>>(
      '${_base(animalId)}/registered-animals',
      queryParameters: {'q': query},
    );
    return (response.data!['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(_candidate)
        .toList();
  }

  GenealogyCandidate _candidate(Map<String, dynamic> item) =>
      GenealogyCandidate(
        sex: item['sex'] as String?,
        species: item['species'] as String?,
        id: item['id'] as String,
        name: item['name'] as String,
        code: item['code'] as String,
        sameOwner: item['sameOwner'] as bool,
        ownerName: item['ownerName'] as String?,
        ownerEmail: item['ownerEmail'] as String?,
        birthDate: item['unknownBirthDate'] == true
            ? null
            : StringFormatters.parseCivilDate(item['birthDate'] as String?),
        unknownBirthDate: item['unknownBirthDate'] == true,
        approximateAgeMinMonths: item['approximateAgeMinMonths'] as int?,
        approximateAgeMaxMonths: item['approximateAgeMaxMonths'] as int?,
        isAlive: item['isAlive'] as bool?,
        deathDate: StringFormatters.parseCivilDate(
          item['deathDate'] as String?,
        ),
        profilePictureUrl: validAnimalImageUrl(
          item['profilePictureUrl'] as String?,
          allowInsecureHttp: false,
        ),
      );

  DateTime? _registeredBirthDate(Map? animal) =>
      animal?['unknownBirthDate'] == true
      ? null
      : DateTime.tryParse(animal?['birthDate'] as String? ?? '');

  DateTime? _manualBirthDate(Map details) => details['unknownBirthDate'] == true
      ? null
      : StringFormatters.parseCivilDate(details['birthDate'] as String?);

  GenealogyWriteFailure? _speciesFailure(ApiException error) =>
      error.statusCode != 409
      ? null
      : switch (error.backendMessage) {
          'GENEALOGY_SPECIES_MISMATCH' => GenealogyWriteFailure.speciesMismatch,
          'GENEALOGY_SPECIES_UNKNOWN' => GenealogyWriteFailure.speciesUnknown,
          _ => null,
        };

  Future<T> _write<T>(Future<T> operation) async {
    try {
      return await operation;
    } on ApiException catch (error) {
      final reason =
          _speciesFailure(error) ??
          switch (error.statusCode ?? 0) {
            403 => GenealogyWriteFailure.forbidden,
            404 => GenealogyWriteFailure.missing,
            409
                when error.backendMessage ==
                    'This animal already has two parents' =>
              GenealogyWriteFailure.parentLimit,
            409
                when error.backendMessage ==
                    'The original parentage approval could not be verified for the current owners' =>
              GenealogyWriteFailure.parentageApprovalUnverified,
            409 => GenealogyWriteFailure.conflict,
            400
                when error.backendMessage?.contains(
                      'property familyPartnerId should not exist',
                    ) ==
                    true =>
              GenealogyWriteFailure.unsupportedPartner,
            400 || 422 => null,
            >= 400 && < 500 => GenealogyWriteFailure.rejected,
            _ => null,
          };
      if (reason == null) rethrow;
      throw reason;
    }
  }

  @override
  Future<String> createManual(
    String animalId,
    ManualGenealogyRelative relative,
    String intentId,
  ) async {
    final data = {
      ..._manualDetails(relative),
      'relationship': relative.relationship.apiValue,
      if (relative.anchorId != null) 'anchorId': relative.anchorId,
      if (relative.familyPartnerId != null)
        'familyPartnerId': relative.familyPartnerId,
    };
    final response = await _write(
      _api.post<Map<String, dynamic>>(
        '${_base(animalId)}/manual-relatives',
        data: data,
        options: Options(headers: {'Idempotency-Key': intentId}),
      ),
    );
    return response.data!['id'] as String;
  }

  Map<String, Object> _manualDetails(ManualGenealogyRelative relative) => {
    'name': relative.name,
    if (relative.sex case final sex?) 'sex': sex.name.toUpperCase(),
    if (relative.approximateAge case (final min, final max)) ...{
      'unknownBirthDate': true,
      'approximateAgeMinMonths': min,
      'approximateAgeMaxMonths': max,
    } else if (relative.birthDate case final date?)
      'birthDate': date.toIso8601String().split('T').first,
    'isAlive': relative.isAlive,
    if (!relative.isAlive && relative.deathDate != null)
      'deathDate': relative.deathDate!.toIso8601String().split('T').first,
  };

  Map<String, Object?> _memberBody(GenealogyMemberInput member) {
    if (member.manual case final details?) {
      return {'type': 'MANUAL', 'details': _manualDetails(details)};
    }
    return {'type': 'REGISTERED', 'animalId': member.animalId};
  }

  Future<Map<String, dynamic>> _postIntent(
    String path,
    Map<String, Object?> body,
    String intentId,
  ) async {
    final response = await _write(
      _api.post<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(headers: {'Idempotency-Key': intentId}),
      ),
    );
    return response.data!;
  }

  String _branchPath(String animalId, String branchId) =>
      '${_base(animalId)}/family-branches/${Uri.encodeComponent(branchId)}';

  @override
  Future<PersistentGenealogyBranch> createBranch(
    String animalId,
    String intentId, {
    GenealogyMemberInput? child,
  }) async => _branch(
    await _postIntent('${_base(animalId)}/family-branches', {
      if (child != null) 'child': _memberBody(child),
    }, intentId),
  );

  @override
  Future<PersistentGenealogyBranch> addBranchMember(
    String animalId,
    String branchId,
    GenealogyMemberInput member,
    String intentId, {
    required bool partner,
    String? childAnimalId,
  }) async {
    final updated = _branch(
      await _postIntent(
        '${_branchPath(animalId, branchId)}/${partner ? 'partner' : 'children'}',
        {
          ..._memberBody(member),
          if (childAnimalId != null) 'childAnimalId': childAnimalId,
        },
        intentId,
      ),
    );
    return updated;
  }

  @override
  Future<void> requestFirstParent(
    String animalId,
    String parentAnimalId,
    String intentId,
  ) async {
    await _postIntent('${_base(animalId)}/first-parent-requests', {
      'parentAnimalId': parentAnimalId,
    }, intentId);
  }

  @override
  Future<void> requestBranchPartner(
    String animalId,
    String branchId,
    String candidateId,
    String intentId, {
    bool inviteChildrenSeparately = false,
    String? childAnimalId,
    String? manualChildId,
  }) async {
    final includesChild = childAnimalId != null || manualChildId != null;
    if (childAnimalId != null && manualChildId != null) {
      throw ArgumentError('A combined request can select only one child');
    }
    if (inviteChildrenSeparately && includesChild) {
      throw ArgumentError(
        'A combined request cannot invite children separately',
      );
    }
    final created = await _postIntent(
      '${_branchPath(animalId, branchId)}/partner-requests',
      {
        'candidateAnimalId': candidateId,
        if (childAnimalId != null) 'childAnimalId': childAnimalId,
        if (manualChildId != null) 'manualChildId': manualChildId,
        if (inviteChildrenSeparately) 'inviteChildrenSeparately': true,
      },
      intentId,
    );
    final process = _parentProcess(
      (created['familyPartner'] as Map?)?['process'],
    );
    if (process != null || includesChild) {
      await request(process?.id ?? created['id'] as String);
    }
  }

  @override
  Future<void> requestFamilyCompletion(
    String animalId,
    String intentId, {
    required String rootAnimalId,
    required String candidateAnimalId,
    required String childAnimalId,
  }) async {
    final created =
        await _postIntent('${_base(animalId)}/family-completion-requests', {
          'rootAnimalId': rootAnimalId,
          'candidateAnimalId': candidateAnimalId,
          'childAnimalId': childAnimalId,
        }, intentId);
    await request(created['id'] as String);
  }

  @override
  Future<void> requestFamilyChild(
    String animalId,
    GenealogyMemberInput child,
    String intentId, {
    String? branchId,
    String? partnerAnimalId,
    bool associateConfirmed = false,
    bool linkExistingChild = false,
  }) async {
    if (branchId != null && partnerAnimalId != null) {
      throw ArgumentError('Choose either a branch or a legacy partner');
    }
    Future<Map<String, dynamic>> send() async {
      try {
        final response = await _api.post<Map<String, dynamic>>(
          '${_base(animalId)}/family-child-requests',
          data: {
            if (branchId != null) 'familyBranchId': branchId,
            if (partnerAnimalId != null) 'partnerAnimalId': partnerAnimalId,
            'child': _memberBody(child),
            if (associateConfirmed) 'associateConfirmed': true,
            if (linkExistingChild) 'linkExistingChild': true,
          },
          options: Options(headers: {'Idempotency-Key': intentId}),
        );
        return response.data!;
      } on ApiException catch (error) {
        const directMessage =
            'Use the direct family branch operation for animals of the same owner';
        if (error.statusCode != 409 ||
            (error.backendMessage ?? error.message) != directMessage ||
            partnerAnimalId != null ||
            associateConfirmed) {
          rethrow;
        }
        if (branchId == null) {
          await createBranch(animalId, intentId, child: child);
        } else {
          await addBranchMember(
            animalId,
            branchId,
            child,
            intentId,
            partner: false,
          );
        }
        return {};
      }
    }

    final created = await _write(send());
    if (branchId == null &&
        partnerAnimalId == null &&
        child.animalId != null &&
        created['status'] != null) {
      await request(created['id'] as String);
    }
  }

  @override
  Future<void> removeBranchMember(
    String animalId,
    String branchId,
    String memberId,
    GenealogyRelationship relationship,
    String intentId,
  ) async {
    await _write(
      _api.delete<dynamic>(
        '${_branchPath(animalId, branchId)}/members/${Uri.encodeComponent(memberId)}',
        queryParameters: {
          'relationship': relationship.isParent
              ? 'PARENT'
              : relationship.apiValue,
        },
        options: Options(headers: {'Idempotency-Key': intentId}),
      ),
    );
  }

  @override
  Future<void> deleteManualRelative(String animalId, String relativeId) async {
    await _write(
      _api.delete<dynamic>(
        '${_base(animalId)}/manual-relatives/${Uri.encodeComponent(relativeId)}',
      ),
    );
  }

  @override
  Future<void> unlink(
    String animalId,
    String relativeAnimalId,
    GenealogyRelationship relationship,
  ) async {
    await _write(
      _api.delete<dynamic>(
        '${_base(animalId)}/registered-links/${Uri.encodeComponent(relativeAnimalId)}',
        queryParameters: {'relationship': relationship.apiValue},
      ),
    );
  }

  @override
  Future<String> uploadPhoto(
    String animalId,
    String relativeId,
    String path,
    String intentId, {
    String? photoRevision,
  }) async {
    const maxBytes = 2 * 1024 * 1024;
    final oversized = await File(path).length() > maxBytes;
    final extension = path.split('.').last.toLowerCase();
    final sourceFormat = switch (extension) {
      'jpg' || 'jpeg' => 'jpeg',
      'png' || 'webp' => extension,
      _ => throw const ApiException(
        message: 'Selecciona una foto JPEG, PNG o WebP.',
      ),
    };
    final format = oversized ? 'jpeg' : sourceFormat;
    final bytes = oversized
        ? await _media.compressImage(
            path,
            minWidth: 1200,
            minHeight: 600,
            quality: 85,
          )
        : await _media.readBytes(path);
    if (bytes == null || bytes.length > maxBytes) {
      throw const ApiException(message: 'La foto debe pesar como máximo 2 MB.');
    }
    final response = await _write(
      _api.put<Map<String, dynamic>>(
        '${_base(animalId)}/manual-relatives/${Uri.encodeComponent(relativeId)}/photo',
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(
            bytes,
            filename: 'photo.$format',
            contentType: DioMediaType('image', format),
          ),
        }),
        options: Options(
          headers: {
            'Idempotency-Key': intentId,
            'If-Match': '"${photoRevision ?? '0'}"',
          },
        ),
      ),
    );
    return response.data!['photoRevision'].toString();
  }

  @override
  Future<String?> photo(
    String animalId,
    String relativeId, {
    String? periodId,
  }) async {
    final response = await _api.get<Map<String, dynamic>>(
      '${_base(animalId, periodId)}/manual-relatives/'
      '${Uri.encodeComponent(relativeId)}/photo/download-url',
    );
    return validAnimalImageUrl(response.data?['downloadUrl'] as String?);
  }

  @override
  Future<void> link(
    String animalId,
    GenealogyCandidate candidate,
    GenealogyRelationship relationship,
    String intentId, {
    String? familyPartnerId,
  }) async {
    if (!candidate.sameOwner && familyPartnerId != null) {
      throw GenealogyWriteFailure.unsupportedPartner;
    }
    await _write(
      _api.post<dynamic>(
        candidate.sameOwner ? '${_base(animalId)}/registered-links' : _requests,
        data: {
          if (!candidate.sameOwner) 'animalId': animalId,
          'relativeAnimalId': candidate.id,
          'relationship': relationship.apiValue,
          if (familyPartnerId != null) 'familyPartnerId': familyPartnerId,
        },
        options: candidate.sameOwner
            ? null
            : Options(headers: {'Idempotency-Key': intentId}),
      ),
    );
  }

  @override
  Future<void> cancel(String requestId) async {
    await _api.post<dynamic>(
      '$_requests/${Uri.encodeComponent(requestId)}/cancel',
    );
  }

  @override
  Future<GenealogyRequest> request(String requestId) async =>
      _request(await _requestItem(requestId));

  Future<Map<String, dynamic>> _requestItem(String requestId) async {
    final response = await _api.get<Map<String, dynamic>>(
      '$_requests/${Uri.encodeComponent(requestId)}',
    );
    final item = response.data!;
    if (item['id'] != requestId) {
      throw const FormatException('Invalid request ID');
    }
    return item;
  }

  @override
  Future<List<GenealogyRequest>> requests({required bool incoming}) async =>
      (await _list(
        _requests,
        query: {'direction': incoming ? 'INCOMING' : 'OUTGOING'},
      )).map(_request).toList();

  GenealogyRequest _request(Map<String, dynamic> item) {
    final source = item['source'] as Map;
    final target = item['target'] as Map;
    final partner = item['familyPartner'] as Map?;
    final child = item['familyChild'] as Map?;
    final initiatedByChild = child?['initiatedByChild'] == true;
    final approvals = (partner?['approvals'] ?? child?['approvals']) as Map?;
    return GenealogyRequest(
      id: item['id'] as String,
      sourceName: source['name'] as String,
      sourceAnimalId: source['animalId'] as String?,
      targetName: target['name'] as String,
      targetAnimalId: target['animalId'] as String,
      sourceCode: source['code'] as String? ?? '',
      targetCode: target['code'] as String? ?? '',
      senderName: item['senderName'] as String?,
      senderProfilePictureUrl: validAnimalImageUrl(
        item['senderProfilePictureUrl'] as String?,
        allowInsecureHttp: false,
      ),
      responderName: item['responderName'] as String?,
      responderProfilePictureUrl: validAnimalImageUrl(
        item['responderProfilePictureUrl'] as String?,
        allowInsecureHttp: false,
      ),
      relationship: GenealogyRelationship.parse(item['relationship']),
      status: item['status'] as String,
      parentProcess: _parentProcess(partner?['process']),
      parentProcessId: partner?['processId'] as String?,
      incoming: item['direction'] == 'INCOMING',
      closureReason: item['closureReason'] as String?,
      createdAt: DateTime.tryParse(item['createdAt'] as String? ?? ''),
      expiresAt: DateTime.tryParse(item['expiresAt'] as String? ?? ''),
      resolvedAt: DateTime.tryParse(item['resolvedAt'] as String? ?? ''),
      linkId: item['linkId'] as String?,
      initiatorAnimalId: partner?['initiatorAnimalId'] as String?,
      initiatedByChild: initiatedByChild,
      familyBranchId:
          (partner?['familyBranchId'] ??
                  child?['familyBranchId'] ??
                  item['familyBranchId'])
              as String?,
      approvals: approvals == null
          ? null
          : (
              requiredCount: approvals['required'] as int? ?? 0,
              accepted: approvals['accepted'] as int? ?? 0,
              canDecide: approvals['canDecide'] == true,
              viewerDecision: approvals['viewerDecision'] as String?,
            ),
      familyPartner: partner == null
          ? null
          : (
              children: [
                for (final member in (partner['children'] as List? ?? const []))
                  _member(
                    member as Map<String, dynamic>,
                    GenealogyRelationship.child,
                    requestId:
                        member['id'] == null && member['animalId'] == null
                        ? item['id'] as String
                        : null,
                  ),
              ],
              inviteChildrenSeparately:
                  partner['inviteChildrenSeparately'] == true,
              childRequestIds: (partner['childRequestIds'] as List? ?? const [])
                  .cast<String>(),
            ),
      familyChild: child == null
          ? null
          : (
              child: _member(
                (child['child'] ?? (initiatedByChild ? source : null))
                    as Map<String, dynamic>,
                GenealogyRelationship.child,
                requestId: item['id'] as String,
              ),
              partnerRequestId: child['partnerRequestId'] as String?,
              familyBranchId:
                  child['familyBranchId'] as String? ??
                  item['familyBranchId'] as String?,
            ),
    );
  }

  @override
  Future<GenealogyRequest> decide(
    String requestId, {
    required bool accept,
  }) async {
    try {
      final response = await _api.post<Map<String, dynamic>>(
        '$_requests/${Uri.encodeComponent(requestId)}/decision',
        data: {'decision': accept ? 'ACCEPT' : 'REJECT'},
      );
      final item = response.data;
      if (item != null &&
          item['id'] == requestId &&
          item['familyChild'] == null &&
          item['familyPartner'] == null) {
        return _request(item);
      }
    } on ApiException catch (error) {
      if (_speciesFailure(error) case final failure?) throw failure;
      if (error.statusCode != null &&
          error.statusCode != 409 &&
          error.statusCode != 502 &&
          error.statusCode != 503) {
        rethrow;
      }
    }
    return request(requestId);
  }
}
