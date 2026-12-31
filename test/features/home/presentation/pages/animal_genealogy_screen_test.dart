import '../../../../helpers/tooltip_finder.dart';
import 'dart:async' show Completer;
import 'dart:io';
import 'dart:ui' as ui;
import 'package:animal_record/features/home/presentation/utils/genealogy_line_router.dart';

import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/services/media_file_service.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/widgets/buttons/custom_radio_button.dart';
import 'package:animal_record/core/widgets/dropdowns/app_dropdown.dart';
import 'package:animal_record/core/widgets/inputs/custom_date_field.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/data/repositories/animal_genealogy_repository_impl.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/entities/animal_entity.dart';
import 'package:animal_record/features/home/domain/entities/genealogy_family_branch.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_genealogy_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_photo_edit.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_picture.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_record_search_field.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_page_layout.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_relative_form.dart';
import 'package:animal_record/features/home/presentation/widgets/genealogy_registered_detail.dart';
import 'package:dio/dio.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:logger/logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends Mock implements AnimalGenealogyRepository {
  _Repository() {
    when(
      () => familyBranches(any(), periodId: any(named: 'periodId')),
    ).thenAnswer((_) async => []);
  }

  @override
  GenealogyTreeReader beginTreeRead({GenealogyReadError? onError}) =>
      (animalId, {periodId, registeredOnly = false}) =>
          tree(animalId, periodId: periodId);
}

class _Media extends Mock implements MediaFileService {}

class _FamilyFixture {
  _FamilyFixture(_Repository repository) {
    registerFallbackValue(const GenealogyMemberInput.registered('fallback'));
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => id == null ? [] : [branch]);
    when(
      () => repository.createBranch('root', any(), child: any(named: 'child')),
    ).thenAnswer((call) async {
      id = 'persistent-branch';
      final child = call.namedArguments[#child] as GenealogyMemberInput?;
      if (child != null) {
        children.add(member(child, GenealogyRelationship.child));
      }
      return branch;
    });
    when(
      () => repository.addBranchMember(
        'root',
        'persistent-branch',
        any(),
        any(),
        partner: any(named: 'partner'),
        childAnimalId: any(named: 'childAnimalId'),
      ),
    ).thenAnswer((call) async {
      final input = call.positionalArguments[2] as GenealogyMemberInput;
      if (call.namedArguments[#partner] == true) {
        partner = member(input, GenealogyRelationship.partner);
      } else {
        children.add(member(input, GenealogyRelationship.child));
      }
      return branch;
    });
  }

  String? id;
  GenealogyRelative? partner;
  final children = <GenealogyRelative>[];

  PersistentGenealogyBranch get branch => PersistentGenealogyBranch(
    id: id!,
    root: const GenealogyRelative(
      id: 'root',
      relativeAnimalId: 'root',
      name: 'Thor',
      relationship: GenealogyRelationship.partner,
    ),
    partner: partner,
    children: List.of(children),
    revision: '1',
  );

  GenealogyRelative member(
    GenealogyMemberInput input,
    GenealogyRelationship role,
  ) {
    if (input.animalId case final id?) {
      return GenealogyRelative(
        id: id,
        relativeAnimalId: id,
        name: id,
        relationship: role,
        familyBranchId: this.id,
      );
    }
    final name = input.manual!.name;
    return GenealogyRelative(
      id: name,
      name: name,
      relationship: role,
      isManual: true,
      familyBranchId: id,
      approximateAgeMinMonths: name == 'Nube' ? 6 : null,
      approximateAgeMaxMonths: name == 'Nube' ? 6 : null,
    );
  }
}

class _GetAnimalById extends Mock implements GetAnimalByIdUseCase {}

class _AuthBloc extends Mock implements AuthBloc {}

const _animal = AnimalModel(
  id: 'root',
  name: 'Thor',
  code: 'AR-F001',
  family: 'Felino',
  species: 'CAT',
);

void main() {
  for (final pending in [false, true]) {
    test('separates crossing family lines (pending: $pending)', () {
      const vertical = (Offset(74, 0), Offset(74, 156));
      const horizontal = (Offset(-106, 49), Offset(320, 49));
      final router = GenealogyLineRouter([
        Rect.fromCircle(center: vertical.$2, radius: 31),
      ], []);
      final (solid, dashed) = router.routeTree(
        [vertical, if (!pending) horizontal],
        [if (pending) horizontal],
      );
      final links = [...solid, ...dashed];
      for (final (a, b) in links) {
        for (final (c, d) in links) {
          expect(
            Rect.fromPoints(a, b).overlaps(Rect.fromPoints(c, d)),
            isFalse,
          );
        }
      }
      final path = pending ? dashed : solid.skip(1);
      expect(path.first.$1, horizontal.$1);
      expect(path.last.$2, horizontal.$2);
    });
  }

  for (final vertical in [true, false]) {
    test('routes around a grazing circle (vertical: $vertical)', () {
      const from = Offset.zero;
      final to = vertical ? const Offset(0, 312) : const Offset(312, 0);
      final center = vertical ? const Offset(32, 156) : const Offset(156, 32);
      final circle = Rect.fromCircle(center: center, radius: 31);
      final router = GenealogyLineRouter([
        Rect.fromCircle(center: from, radius: 31),
        Rect.fromCircle(center: to, radius: 31),
        circle,
      ], []);
      final path = router.route([(from, to)]);
      var point = from;
      for (final (start, end) in path) {
        expect(start, point);
        expect(start.dx == end.dx || start.dy == end.dy, isTrue);
        expect(
          Rect.fromPoints(start, end).overlaps(circle.inflate(12)),
          isFalse,
        );
        point = end;
      }
      expect(point, to);
    });
  }

  for (final entry in <String?, String>{
    ' male ': 'Macho',
    'FEMALE': 'Hembra',
    null: 'No disponible',
    '': 'No disponible',
  }.entries) {
    testWidgets('relative detail always shows sex for ${entry.key}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRegisteredDetail(
            animal: GenealogyRelative(
              id: 'relative',
              name: 'Animal',
              relationship: GenealogyRelationship.sibling,
              sex: entry.key,
            ),
            photo: const SizedBox(),
          ),
        ),
      );
      expect(find.text('Sexo'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
    });
  }
  for (final ownerName in ['Tutora vigente', null]) {
    test('connected detail reads current optional owner $ownerName', () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.path, '/animals/root/genealogy/connected/sibling');
              expect(request.queryParameters, {
                'section': 'family-branches',
                'via': 'parent',
              });
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {
                    'animal': {
                      'id': 'sibling',
                      'name': 'Hermano',
                      'sex': 'MALE',
                      'unknownBirthDate': true,
                      'approximateAgeMinMonths': 6,
                      'approximateAgeMaxMonths': 12,
                      if (ownerName != null) 'ownerName': ownerName,
                    },
                    'items': [],
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final detail = await repository.connectedDetail(
        'root',
        'sibling',
        via: ['parent'],
      );
      expect(detail.tutorName, ownerName);
      expect(detail.readOnly, isTrue);
      expect(detail.relativeAnimalId, 'sibling');
      expect(detail.sex, 'MALE');
      expect(detail.birthDate, isNull);
      expect(detail.approximateAgeMinMonths, 6);
      expect(detail.approximateAgeMaxMonths, 12);
    });
  }

  test(
    'connected detail reads the profile from registered links when family branches returns 404',
    () async {
      final sections = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.queryParameters['via'], 'sibling');
              final section = request.queryParameters['section'] as String;
              sections.add(section);
              if (section == 'family-branches') {
                handler.reject(
                  DioException(
                    requestOptions: request,
                    type: DioExceptionType.badResponse,
                    response: Response(
                      requestOptions: request,
                      statusCode: 404,
                      data: {'message': 'Connected genealogy was not found'},
                    ),
                  ),
                );
              } else {
                handler.resolve(
                  Response(
                    requestOptions: request,
                    statusCode: 200,
                    data: {
                      'animal': {
                        'id': 'nephew',
                        'name': 'Sobrino',
                        'sex': 'MALE',
                        'ownerName': 'Tutora del sobrino',
                      },
                      'items': [],
                    },
                  ),
                );
              }
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final detail = await repository.connectedDetail(
        'root',
        'nephew',
        via: ['sibling'],
      );
      expect(sections, ['family-branches', 'registered-links']);
      expect(detail.tutorName, 'Tutora del sobrino');
      expect(detail.sex, 'MALE');
    },
  );

  for (final status in [403, 404]) {
    test('connected detail propagates access denial $status', () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) => handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: request,
                  statusCode: status,
                  data: {'message': 'Denied'},
                ),
              ),
            ),
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      await expectLater(
        repository.connectedDetail('root', 'sibling'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'status', status),
        ),
      );
    });
  }
  test(
    'a pending manual parentage request does not duplicate the saved child',
    () {
      const child = GenealogyRelative(
        id: 'manual',
        name: 'Cría Manual',
        isManual: true,
        relationship: GenealogyRelationship.child,
        parentIds: ['root'],
      );
      const pending = GenealogyRelative(
        id: 'request',
        memberId: 'manual',
        name: 'Cría Manual',
        isManual: true,
        pending: true,
        familyBranchId: 'family',
        relationship: GenealogyRelationship.child,
      );
      final result = projectGenealogyBranches(
        'root',
        [pending],
        [
          const PersistentGenealogyBranch(
            id: 'family',
            revision: '1',
            root: GenealogyRelative(
              id: 'root',
              name: 'Root',
              relationship: GenealogyRelationship.partner,
            ),
            children: [child],
            pendingChildren: [pending],
          ),
        ],
        {},
      );
      expect(result.branches.single.children, hasLength(1));
      expect(result.branches.single.children.single!.pending, isFalse);
      expect(result.items.where((item) => item.pending), isEmpty);
    },
  );
  test(
    'requests the first parent and projects the pending request detail',
    () async {
      const base = '/animals/pelos/genealogy';
      const requests = '/animal-genealogy/requests';
      final calls = <RequestOptions>[];
      final summary = {
        'id': 'first-request',
        'status': 'PENDING',
        'relationship': 'CHILD',
        'source': {'animalId': 'pelos', 'name': 'Pelos'},
        'target': {'animalId': 'silvestre', 'name': 'Silvestre'},
        'familyChild': {'initiatedByChild': true, 'familyBranchId': 'family'},
      };
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              calls.add(options);
              final data = switch (options.path) {
                '$base/first-parent-requests' => summary,
                requests => {
                  'items': [summary],
                },
                '$requests/first-request' => {
                  ...summary,
                  'target': {
                    'animalId': 'silvestre',
                    'name': 'Silvestre Pérez',
                  },
                },
                _ => {'items': []},
              };
              handler.resolve(Response(requestOptions: options, data: data));
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );

      await repository.requestFirstParent('pelos', 'silvestre', 'first-intent');
      expect(calls.first.path, '$base/first-parent-requests');
      expect(calls.first.headers['Idempotency-Key'], 'first-intent');
      expect(calls.first.data, {'parentAnimalId': 'silvestre'});

      final parent = (await repository.tree('pelos')).single;
      expect(parent.id, 'first-request');
      expect(parent.familyBranchId, 'family');
      expect(parent.relativeAnimalId, 'silvestre');
      expect(parent.name, 'Silvestre Pérez');
      expect(parent.relationship, GenealogyRelationship.parent);
      expect(parent.pending, isTrue);
    },
  );

  test(
    'completes the same branch and reads approvals for each viewer',
    () async {
      const requestPath = '/animal-genealogy/requests/request';
      final calls = <RequestOptions>[];
      var failed = false;
      var accepted = false;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              calls.add(options);
              if (calls.length == 1) {
                failed = true;
                handler.reject(DioException(requestOptions: options));
                return;
              }
              if (options.path.endsWith('/decision')) accepted = true;
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'id': 'request',
                    'direction': 'INCOMING',
                    'relationship': 'PARTNER',
                    'status': 'PENDING',
                    'source': {'animalId': 'silvestre', 'name': 'Silvestre'},
                    'target': {'animalId': 'athena', 'name': 'Athena'},
                    'familyPartner': {
                      'familyBranchId': 'branch',
                      'initiatorAnimalId': 'pelos',
                      'children': [
                        {'id': 'pelos', 'type': 'REGISTERED', 'name': 'Pelos'},
                      ],
                      'approvals': {
                        'required': 2,
                        'accepted': accepted ? 1 : 0,
                        'canDecide': !accepted,
                        'viewerDecision': accepted ? 'ACCEPT' : null,
                      },
                    },
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      Future<void> submit() => repository.requestBranchPartner(
        'pelos',
        'branch',
        'athena',
        'branch-intent',
        childAnimalId: 'pelos',
      );
      await expectLater(submit(), throwsA(anything));
      expect(failed, isTrue);
      await submit();
      expect(
        calls.take(2).map((call) => call.path),
        List.filled(
          2,
          '/animals/pelos/genealogy/family-branches/branch/partner-requests',
        ),
      );
      for (final call in calls.take(2)) {
        expect(call.headers['Idempotency-Key'], 'branch-intent');
        expect(call.data, {
          'candidateAnimalId': 'athena',
          'childAnimalId': 'pelos',
        });
      }
      expect(calls[2].path, requestPath);
      await repository.requestFamilyCompletion(
        'athena',
        'completion-intent',
        rootAnimalId: 'silvestre',
        candidateAnimalId: 'athena',
        childAnimalId: 'pelos',
      );
      expect(
        calls[3].path,
        '/animals/athena/genealogy/family-completion-requests',
      );
      expect(calls[3].headers['Idempotency-Key'], 'completion-intent');
      expect(calls[3].data, {
        'rootAnimalId': 'silvestre',
        'candidateAnimalId': 'athena',
        'childAnimalId': 'pelos',
      });
      final pending = await repository.request('request');
      expect(pending.familyBranchId, 'branch');
      expect(pending.initiatorAnimalId, 'pelos');
      expect(pending.completionChild?.name, 'Pelos');
      expect(pending.canDecide, isTrue);
      final updated = await repository.decide('request', accept: true);
      expect(calls[calls.length - 2].path, '$requestPath/decision');
      expect(calls.last.path, requestPath);
      expect(updated.awaitingOtherApproval, isTrue);
      expect(updated.canDecide, isFalse);
    },
  );

  test(
    'reads civil dates and approximate ages from both ID search responses',
    () async {
      const base = {
        'id': 'candidate',
        'name': 'Luna',
        'code': 'AR-F004',
        'sameOwner': false,
        'species': 'CAT',
      };
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              final item = {
                ...base,
                if (options.queryParameters.containsKey('q')) ...{
                  'unknownBirthDate': true,
                  'approximateAgeMinMonths': 0,
                  'approximateAgeMaxMonths': 6,
                } else
                  'birthDate': '2025-03-10T00:00:00+05:00',
              };
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: options.queryParameters.containsKey('q')
                      ? {
                          'items': [item],
                        }
                      : item,
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final exact = await repository.findAnimal('root', 'AR-F004');
      expect(exact?.birthDate, DateTime(2025, 3, 10));
      final approximate = (await repository.suggestAnimals(
        'root',
        'AR-F00',
      )).single;
      expect(approximate.birthDate, isNull);
      expect(approximate.unknownBirthDate, isTrue);
      expect(approximate.approximateAgeMinMonths, 0);
      expect(approximate.approximateAgeMaxMonths, 6);
    },
  );

  for (final (code, failure) in [
    ('GENEALOGY_SPECIES_MISMATCH', GenealogyWriteFailure.speciesMismatch),
    ('GENEALOGY_SPECIES_UNKNOWN', GenealogyWriteFailure.speciesUnknown),
  ]) {
    test(
      'preserves the species conflict in creation and acceptance for $code',
      () async {
        final calls = <String>[];
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                calls.add(options.path);
                handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response(
                      requestOptions: options,
                      statusCode: 409,
                      data: {'message': code},
                    ),
                  ),
                );
              },
            ),
          );
        final repository = AnimalGenealogyRepositoryImpl(
          ApiClient(
            dio: dio,
            logger: Logger(level: Level.off),
          ),
          _Media(),
        );
        await expectLater(
          repository.createBranch('root', 'intent'),
          throwsA(failure),
        );
        await expectLater(
          repository.decide('request', accept: true),
          throwsA(failure),
        );
        expect(calls, [
          '/animals/root/genealogy/family-branches',
          '/animal-genealogy/requests/request/decision',
        ]);
      },
    );
  }

  test(
    'family decisions read current state after successful and uncertain writes',
    () async {
      const path = '/animal-genealogy/requests/request';
      final payload = {
        'id': 'request',
        'direction': 'INCOMING',
        'relationship': 'CHILD',
        'source': {'animalId': 'root', 'name': 'Thor'},
        'target': {'animalId': 'partner', 'name': 'Luna'},
        'senderName': 'Lorena Villa',
        'senderProfilePictureUrl': 'https://example.com/sender.jpg',
        'responderName': 'María Ruiz',
        'responderProfilePictureUrl': 'https://example.com/responder.jpg',
        'status': 'PENDING',
        'familyChild': {
          'familyBranchId': 'branch',
          'child': {'id': 'child', 'type': 'REGISTERED', 'name': 'Lilo'},
          'approvals': {
            'required': 2,
            'accepted': 1,
            'canDecide': false,
            'viewerDecision': 'ACCEPT',
          },
        },
      };
      final operations = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              operations.add(options.method);
              if (operations.length == 3) {
                handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response(
                      requestOptions: options,
                      statusCode: 409,
                    ),
                  ),
                );
                return;
              }
              expect(
                options.path,
                options.method == 'GET' ? path : '$path/decision',
              );
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    ...payload,
                    if (operations.length == 4) 'status': 'ACCEPTED',
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final pending = await repository.decide('request', accept: true);
      expect(pending.awaitingOtherApproval, isTrue);
      expect(pending.senderName, 'Lorena Villa');
      expect(pending.senderProfilePictureUrl, 'https://example.com/sender.jpg');
      expect(pending.responderName, 'María Ruiz');
      expect(
        pending.responderProfilePictureUrl,
        'https://example.com/responder.jpg',
      );
      expect(pending.canDecide, isFalse);
      expect(pending.approvals?.requiredCount, 2);
      expect(pending.familyChild?.child.relativeAnimalId, 'child');
      expect(
        (await repository.decide('request', accept: true)).status,
        'ACCEPTED',
      );
      expect(operations, ['POST', 'GET', 'POST', 'GET']);
    },
  );

  test(
    'a failed second page preserves the first page and the other collection',
    () async {
      final errors = <GenealogySection>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              final manual = options.path == '/animals/root/genealogy';
              if (manual && options.queryParameters.containsKey('cursor')) {
                handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response(
                      requestOptions: options,
                      statusCode: 503,
                    ),
                  ),
                );
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    if (manual) 'nextCursor': 'page-two',
                    'items': [
                      if (manual)
                        {
                          'id': 'manual',
                          'name': 'Luna',
                          'relationship': 'PARTNER',
                        },
                      if (options.path.endsWith('/registered-links'))
                        {
                          'id': 'link',
                          'relativeAnimalId': 'child',
                          'relationship': 'CHILD',
                        },
                    ],
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final read = repository.beginTreeRead(
        onError: (_, section) => errors.add(section),
      );
      expect((await read('root')).map((relative) => relative.id), [
        'manual',
        'link',
      ]);
      expect(errors, [GenealogySection.manualRelatives]);
    },
  );

  test(
    'lookup reads optional owner and birth data without requiring them',
    () async {
      const basic = {
        'id': 'registered',
        'name': 'Berlín',
        'code': 'AR-F012',
        'sameOwner': false,
      };
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              final data = request.queryParameters.containsKey('q')
                  ? {
                      'items': [basic],
                    }
                  : {
                      ...basic,
                      'ownerName': 'Lorena Villa',
                      'ownerEmail': 'lore***@exam***',
                      'birthDate': '2017-10-10',
                      'isAlive': false,
                      'deathDate': '2025-10-09',
                    };
              handler.resolve(
                Response(requestOptions: request, statusCode: 200, data: data),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final partial = (await repository.suggestAnimals('root', 'AR-F')).single;
      expect(partial.ownerName, isNull);
      expect(partial.ownerEmail, isNull);
      expect(partial.birthDate, isNull);
      expect(partial.isAlive, isNull);
      final full = await repository.findAnimal('root', 'AR-F012');
      expect(full?.ownerName, 'Lorena Villa');
      expect(full?.ownerEmail, 'lore***@exam***');
      expect(full?.birthDate, DateTime(2017, 10, 10));
      expect(full?.isAlive, isFalse);
      expect(full?.deathDate, DateTime(2025, 10, 9));
    },
  );

  test(
    'uploads a versioned manual photo and reads the historical URL by period',
    () async {
      final folder = await Directory.systemTemp.createTemp('genealogy-photo-');
      addTearDown(() => folder.delete(recursive: true));
      final file = await File(
        '${folder.path}/manual.png',
      ).writeAsBytes([137, 80, 78, 71, 13, 10, 26, 10]);
      final media = _Media();
      when(
        () => media.readBytes(file.path),
      ).thenAnswer((_) => file.readAsBytes());
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              if (request.method == 'PUT') {
                expect(
                  request.path,
                  '/animals/tree/genealogy/manual-relatives/manual/photo',
                );
                expect(request.headers['If-Match'], '"7"');
                expect(request.headers['Idempotency-Key'], 'photo-intent');
                final part = (request.data as FormData).files.single;
                expect(part.key, 'file');
                expect(part.value.contentType.toString(), 'image/png');
                handler.resolve(
                  Response(
                    requestOptions: request,
                    statusCode: 200,
                    data: {'photoRevision': 8},
                  ),
                );
              } else {
                expect(
                  request.path,
                  '/animal-ownership-history/period/genealogy/manual-relatives/manual/photo/download-url',
                );
                handler.resolve(
                  Response(
                    requestOptions: request,
                    statusCode: 200,
                    data: {
                      'downloadUrl': 'https://example.com/history.png',
                      'expiresIn': 300,
                      'photoRevision': 7,
                    },
                  ),
                );
              }
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        media,
      );
      expect(
        await repository.uploadPhoto(
          'tree',
          'manual',
          file.path,
          'photo-intent',
          photoRevision: '7',
        ),
        '8',
      );
      expect(
        await repository.photo('tree', 'manual', periodId: 'period'),
        'https://example.com/history.png',
      );
    },
  );

  test(
    'a closed partnership preserves only the recorded parents of each child',
    () {
      const root = GenealogyRelative(
        id: 'root',
        relativeAnimalId: 'root',
        name: 'Thor',
        relationship: GenealogyRelationship.partner,
      );
      const former = GenealogyRelative(
        id: 'former',
        relativeAnimalId: 'former',
        name: 'Luna',
        relationship: GenealogyRelationship.partner,
      );
      const child = GenealogyRelative(
        id: 'child',
        relativeAnimalId: 'child',
        name: 'Mango',
        relationship: GenealogyRelationship.child,
        parentIds: ['root'],
      );
      const branch = PersistentGenealogyBranch(
        id: 'family',
        root: root,
        partner: former,
        children: [child],
        partnershipEnded: true,
        revision: '2',
      );
      final fromRoot = projectGenealogyBranches('root', [child], [branch], {});
      expect(fromRoot.branches.single.previousPartner, isTrue);
      expect(fromRoot.branches.single.partner, isNull);
      expect(fromRoot.branches.single.children.single!.parentIds, ['root']);
      expect(fromRoot.items, isEmpty);
      final fromChild = projectGenealogyBranches('child', [], [branch], {});
      expect(fromChild.items.single.relativeAnimalId, 'root');
      expect(fromChild.items.single.relationship, GenealogyRelationship.parent);
    },
  );

  test('reads the signed manual detail through the connected branch', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(
              request.path,
              '/animals/root/genealogy/connected/other/manual-relatives/child',
            );
            expect(request.queryParameters, {
              'familyBranchId': 'branch',
              'via': 'first,second',
            });
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'id': 'child',
                  'name': 'Cría',
                  'relationship': 'CHILD',
                  'birthDate': '2020-05-18',
                  'treeAnimalId': 'other',
                  'readOnly': true,
                  'tutorName': 'Lorena Villa',
                  'photoUrl': 'https://example.com/photo.jpg',
                  'photoExpiresIn': 60,
                },
              ),
            );
          },
        ),
      );
    final repository = AnimalGenealogyRepositoryImpl(
      ApiClient(
        dio: dio,
        logger: Logger(level: Level.off),
      ),
      _Media(),
    );
    final details = await repository.manualDetails(
      'root',
      'child',
      familyBranchId: 'branch',
      connectedAnimalId: 'other',
      via: ['first', 'second'],
    );
    expect(details.relative.birthDate, DateTime(2020, 5, 18));
    expect(details.relative.treeAnimalId, 'other');
    expect(details.relative.readOnly, isTrue);
    expect(details.relative.tutorName, 'Lorena Villa');
    expect(details.relative.profilePictureUrl, 'https://example.com/photo.jpg');
    expect(details.photoValidity, const Duration(minutes: 1));
  });

  test(
    'connected sections keep the root, ordered path and their own cursors',
    () async {
      final pages = <(String, String?)>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.path, '/animals/root/genealogy/connected/target');
              expect(request.queryParameters['via'], 'first,second');
              final section = request.queryParameters['section'] as String;
              final cursor = request.queryParameters['cursor'] as String?;
              pages.add((section, cursor));
              if (cursor != null) expect(cursor, 'page-$section');
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {
                    'items': [
                      if (section == 'manual-relatives' && cursor == null)
                        {
                          'id': 'manual',
                          'name': 'Nube',
                          'relationship': 'CHILD',
                        },
                    ],
                    if (cursor == null) 'nextCursor': 'page-$section',
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final connected = await repository.connected(
        'root',
        'target',
        via: ['first', 'second'],
      );
      expect(pages.toSet(), {
        ('manual-relatives', null),
        ('manual-relatives', 'page-manual-relatives'),
        ('registered-links', null),
        ('registered-links', 'page-registered-links'),
        ('family-branches', null),
        ('family-branches', 'page-family-branches'),
      });
      expect(connected.relatives.single.readOnly, isTrue);
      await expectLater(
        repository.connected('root', 'target', via: ['first', 'first']),
        throwsArgumentError,
      );
    },
  );

  test(
    'replacement, child proposal and unlink use their distinct resources',
    () async {
      final calls = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              calls.add(request);
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: request.method == 'DELETE' ? 204 : 201,
                  data: request.method == 'DELETE' ? null : {'id': 'request'},
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      await repository.unlink('root', 'former', GenealogyRelationship.partner);
      await repository.requestBranchPartner(
        'root',
        'family',
        'new',
        'partner-intent',
        inviteChildrenSeparately: true,
      );
      await repository.requestFamilyChild(
        'root',
        const GenealogyMemberInput.registered('child'),
        'child-intent',
        branchId: 'family',
      );
      await repository.requestFamilyChild(
        'root',
        const GenealogyMemberInput.registered('external'),
        'first-child-intent',
      );
      await repository.requestFamilyChild(
        'root',
        const GenealogyMemberInput.registered('external'),
        'association-intent',
        associateConfirmed: true,
      );
      await repository.requestFamilyChild(
        'root',
        const GenealogyMemberInput.registered('child'),
        'filiation-intent',
        branchId: 'family',
        linkExistingChild: true,
      );
      await repository.removeBranchMember(
        'child',
        'family',
        'manual-parent',
        GenealogyRelationship.mother,
        'removal-intent',
      );
      expect(calls.map((request) => request.path), [
        '/animals/root/genealogy/registered-links/former',
        '/animals/root/genealogy/family-branches/family/partner-requests',
        '/animals/root/genealogy/family-child-requests',
        '/animals/root/genealogy/family-child-requests',
        '/animals/root/genealogy/family-child-requests',
        '/animals/root/genealogy/family-child-requests',
        '/animals/child/genealogy/family-branches/family/members/manual-parent',
      ]);
      expect(calls[0].queryParameters, {'relationship': 'PARTNER'});
      expect(calls[1].headers['Idempotency-Key'], 'partner-intent');
      expect(calls[1].data, {
        'candidateAnimalId': 'new',
        'inviteChildrenSeparately': true,
      });
      expect(calls[2].headers['Idempotency-Key'], 'child-intent');
      expect(calls[2].data, {
        'familyBranchId': 'family',
        'child': {'type': 'REGISTERED', 'animalId': 'child'},
      });
      expect(calls[3].data, {
        'child': {'type': 'REGISTERED', 'animalId': 'external'},
      });
      expect(calls[4].data, {
        'associateConfirmed': true,
        'child': {'type': 'REGISTERED', 'animalId': 'external'},
      });
      expect(calls[5].data, {
        'familyBranchId': 'family',
        'linkExistingChild': true,
        'child': {'type': 'REGISTERED', 'animalId': 'child'},
      });
      final removal = calls.last;
      expect(removal.method, 'DELETE');
      expect(removal.queryParameters, {'relationship': 'PARENT'});
      expect(removal.headers['Idempotency-Key'], 'removal-intent');
      expect(removal.data, isNull);
    },
  );

  test(
    'branch reads paginate pending child requests in both directions',
    () async {
      final queries = <Map<String, dynamic>>[];
      const proposal = {
        'id': 'request',
        'status': 'PENDING',
        'familyChild': {
          'familyBranchId': 'family',
          'child': {'type': 'REGISTERED', 'id': 'mango', 'name': 'Mango'},
        },
      };
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              final query = request.queryParameters;
              Map<String, dynamic> data;
              if (request.path.endsWith('/family-branches')) {
                data = {
                  'items': [
                    {
                      'id': 'family',
                      'revision': 1,
                      'root': {'id': 'root', 'name': 'Thor'},
                      'partner': null,
                      'children': [],
                      'pendingPartner': {
                        'requestId': 'partner-request',
                        'candidate': {'id': 'luna', 'name': 'Luna'},
                        'allowsChildWrites': true,
                        'process': {
                          'id': 'process',
                          'status': 'PENDING',
                          'children': [
                            for (var index = 0; index < 5; index++)
                              {
                                'childId': 'child-$index',
                                'requestId': 'approval-$index',
                                'status': index == 0 ? 'READY' : 'PENDING',
                              },
                          ],
                        },
                      },
                    },
                  ],
                };
              } else {
                queries.add(query);
                data =
                    query['direction'] == 'INCOMING' && query['cursor'] == null
                    ? {'items': [], 'nextCursor': 'next'}
                    : {
                        'items': [
                          {...proposal, 'direction': query['direction']},
                        ],
                      };
              }
              handler.resolve(Response(requestOptions: request, data: data));
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final branches = await repository.familyBranches('root');
      expect(queries, hasLength(3));
      expect(
        queries.every(
          (query) =>
              query['familyBranchId'] == 'family' &&
              query['status'] == 'PENDING',
        ),
        isTrue,
      );
      final branch = branches.single;
      expect(branch.allowsChildWrites, isTrue);
      expect(branch.pendingPartner?.id, 'process');
      expect(branch.pendingParentProcess?.children, hasLength(5));
      expect(branch.pendingParentProcess?.children.first.status, 'READY');
      expect(branch.children, isEmpty);
      expect(branch.pendingChildren.single.id, 'request');
      final projected = projectGenealogyBranches('root', [], branches, {});
      expect(projected.branches.single.children.single?.pending, isTrue);
    },
  );

  test(
    'adding a registered child to a manual couple writes to its branch',
    () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'POST');
              expect(
                request.path,
                '/animals/root/genealogy/family-branches/family/children',
              );
              expect(request.headers['Idempotency-Key'], 'branch-child-intent');
              expect(request.data, {'type': 'REGISTERED', 'animalId': 'child'});
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 201,
                  data: {
                    'id': 'family',
                    'root': {
                      'id': 'root',
                      'type': 'REGISTERED',
                      'name': 'Thor',
                    },
                    'partner': {
                      'id': 'manual',
                      'type': 'MANUAL',
                      'name': 'Luna',
                    },
                    'children': [
                      {'id': 'child', 'type': 'REGISTERED', 'name': 'Pino'},
                    ],
                    'revision': 2,
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final branch = await repository.addBranchMember(
        'root',
        'family',
        const GenealogyMemberInput.registered('child'),
        'branch-child-intent',
        partner: false,
      );
      expect(branch.id, 'family');
      expect(branch.partner?.id, 'manual');
      expect(branch.children.single.relativeAnimalId, 'child');
    },
  );

  test(
    'a tree load shares outgoing pages and refreshes them on the next load',
    () async {
      final calls = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              calls.add(options.path);
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'items': [],
                    if (options.path == '/animal-genealogy/requests' &&
                        options.queryParameters['cursor'] == null)
                      'nextCursor': 'page-2',
                  },
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final read = repository.beginTreeRead();
      await Future.wait([
        read('root'),
        read('child'),
        read('parent', registeredOnly: true),
      ]);
      expect(
        calls.where((path) => path == '/animal-genealogy/requests'),
        hasLength(2),
      );
      expect(calls, isNot(contains('/animals/parent/genealogy')));
      await repository.tree('root', periodId: 'history');
      expect(
        calls.where((path) => path == '/animal-genealogy/requests'),
        hasLength(2),
      );
      await repository.tree('root');
      expect(
        calls.where((path) => path == '/animal-genealogy/requests'),
        hasLength(4),
      );
    },
  );

  test('link errors are translated at the repository boundary', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 409,
                  data: {'message': 'This animal already has two parents'},
                ),
              ),
            );
          },
        ),
      );
    final repository = AnimalGenealogyRepositoryImpl(
      ApiClient(
        dio: dio,
        logger: Logger(level: Level.off),
      ),
      _Media(),
    );
    await expectLater(
      repository.link(
        'root',
        const GenealogyCandidate(
          species: 'CAT',
          id: 'animal',
          name: 'Mango',
          code: 'AR-F015',
          sameOwner: true,
        ),
        GenealogyRelationship.parent,
        'intent',
      ),
      throwsA(GenealogyWriteFailure.parentLimit),
    );
  });
  test(
    'same-owner links use the direct endpoint instead of creating a request',
    () async {
      final calls = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              calls.add(options.path);
              expect(options.headers['Idempotency-Key'], isNull);
              expect(options.data, {
                'relativeAnimalId': 'owned-child',
                'relationship': 'CHILD',
              });
              handler.resolve(
                Response(requestOptions: options, statusCode: 201),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      await repository.link(
        'root',
        const GenealogyCandidate(
          species: 'CAT',
          id: 'owned-child',
          name: 'Mango',
          code: 'AR-F015',
          sameOwner: true,
        ),
        GenealogyRelationship.child,
        'unused-key',
      );
      expect(calls, ['/animals/root/genealogy/registered-links']);
    },
  );

  Future<void> openTree(
    WidgetTester tester,
    AnimalGenealogyRepository repository, {
    AuthBloc? auth,
    AnimalModel animal = _animal,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(380, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final tree = RepaintBoundary(
      key: const Key('genealogy-preview'),
      child: MaterialApp(
        home: AnimalGenealogyScreen(animal: animal, repository: repository),
      ),
    );
    await tester.pumpWidget(
      auth == null
          ? tree
          : BlocProvider<AuthBloc>.value(value: auth, child: tree),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'sibling parent lines clear intermediate circles above the tree',
    (tester) async {
      final repository = _Repository();
      final relatives = [
        for (final id in ['parent', 'Chocolate', 'Pelos'])
          GenealogyRelative(
            id: id,
            relativeAnimalId: id,
            name: id,
            relationship: id == 'parent'
                ? GenealogyRelationship.father
                : GenealogyRelationship.sibling,
          ),
      ];
      when(() => repository.tree('root')).thenAnswer((_) async => relatives);
      for (final id in ['Chocolate', 'Pelos']) {
        when(() => repository.connected('root', id)).thenAnswer(
          (_) async => (
            relatives: [
              GenealogyRelative(
                id: 'mother-$id',
                relativeAnimalId: 'mother-$id',
                name: 'Mama $id',
                relationship: GenealogyRelationship.mother,
              ),
            ],
            branches: <PersistentGenealogyBranch>[],
          ),
        );
      }
      await openTree(tester, repository);
      final diagram = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      final dynamic painter = diagram.painter;
      final circles = painter.circleClearances as List<Rect>;
      final lines = painter.lines as List<(Offset, Offset)>;
      expect(circles, hasLength(7));
      expect(painter.verticalOffset, greaterThan(0));
      final upperLink = lines.firstWhere(
        (line) => line.$1.dy < 0 && line.$1.dy == line.$2.dy,
      );
      final origin = Offset(painter.horizontalOffset, painter.verticalOffset);
      final sample = upperLink.$2 + origin - const Offset(12, 0);
      final canvasSize = tester.getSize(find.byWidget(diagram));
      final recorder = ui.PictureRecorder();
      diagram.painter!.paint(Canvas(recorder), canvasSize);
      final picture = recorder.endRecording();
      await tester.runAsync(() async {
        final image = await picture.toImage(
          canvasSize.width.ceil(),
          canvasSize.height.ceil(),
        );
        try {
          final pixels = (await image.toByteData())!;
          final x = sample.dx.round();
          final y = sample.dy.round();
          expect(
            [y - 1, y].any(
              (row) => pixels.getUint8((row * image.width + x) * 4 + 3) > 0,
            ),
            isTrue,
            reason: 'The upper parent connector must survive canvas clipping',
          );
        } finally {
          image.dispose();
          picture.dispose();
        }
      });
      for (final (start, end) in lines) {
        expect(start.dy + painter.verticalOffset, greaterThanOrEqualTo(0));
        expect(end.dy + painter.verticalOffset, greaterThanOrEqualTo(0));
        if (start.dx != end.dx) continue;
        for (final circle in circles) {
          if (circle.center.dy > start.dy && circle.center.dy < end.dy) {
            expect(
              (circle.center.dx - start.dx).abs(),
              greaterThan(circle.width / 2 + 7),
            );
          }
        }
      }
    },
  );

  TransformationController genealogyZoom(WidgetTester tester) =>
      tester
              .widget<ValueListenableBuilder<Matrix4>>(
                find.byKey(const Key('genealogy-zoom')),
              )
              .valueListenable
          as TransformationController;

  testWidgets(
    'fits the genealogy with a fixed floating action and allows zooming out',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);
      final controller = genealogyZoom(tester);
      final button = find.byIcon(Icons.fit_screen_rounded);
      final buttonPosition = tester.getCenter(button);
      controller.value = Matrix4.diagonal3Values(2, 2, 1);
      await tester.pump();
      expect(tester.getCenter(button), buttonPosition);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(controller.value.getMaxScaleOnAxis(), lessThanOrEqualTo(1));
      final viewport = tester.getRect(find.byType(RefreshIndicator));
      final root = tester.getRect(
        configuredTooltip('Agregar parentesco de Thor'),
      );
      expect(viewport.contains(root.center), isTrue);
    },
  );

  Finder animalNode(String name) => find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == name,
  );

  testWidgets('moves a sibling family below an occupied union', (tester) async {
    final repository = _Repository();
    GenealogyRelative member(String id, GenealogyRelationship role) =>
        GenealogyRelative(
          id: id,
          relativeAnimalId: id,
          name: id,
          relationship: role,
        );
    when(() => repository.tree('root')).thenAnswer(
      (_) async => [
        member('Hermana', GenealogyRelationship.sibling),
        member('Hijo', GenealogyRelationship.child),
      ],
    );
    when(() => repository.connected('root', 'Hermana')).thenAnswer(
      (_) async => (
        relatives: [member('Sobrino', GenealogyRelationship.child)],
        branches: <PersistentGenealogyBranch>[],
      ),
    );
    await openTree(tester, repository);
    expect(
      tester.getCenter(animalNode('Sobrino')).dy,
      greaterThan(tester.getCenter(animalNode('Hijo')).dy),
    );
    final diagram = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter?.runtimeType.toString() == '_GenealogyLines',
      ),
    );
    final lines = (diagram.painter as dynamic).lines as List<GenealogySegment>;
    for (final (a, b) in lines) {
      for (final (c, d) in lines) {
        expect(Rect.fromPoints(a, b).overlaps(Rect.fromPoints(c, d)), isFalse);
      }
    }
  });

  testWidgets('pinching across the genealogy viewport zooms in and out', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    await openTree(tester, repository);
    await tester.tap(find.byIcon(Icons.fit_screen_rounded));
    await tester.pumpAndSettle();
    final controller = genealogyZoom(tester);
    final initialScale = controller.value.getMaxScaleOnAxis();
    final viewport = tester.getRect(find.byType(RefreshIndicator));
    final center = viewport.center;
    final first = await tester.createGesture(pointer: 1);
    final second = await tester.createGesture(pointer: 2);
    await first.down(center - const Offset(30, 0));
    await second.down(center + const Offset(30, 0));
    await tester.pump();
    await first.moveTo(center - const Offset(80, 0));
    await second.moveTo(center + const Offset(80, 0));
    await tester.pump();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(initialScale));
    final enlargedScale = controller.value.getMaxScaleOnAxis();
    await first.moveTo(center - const Offset(20, 0));
    await second.moveTo(center + const Offset(20, 0));
    await tester.pump();
    expect(controller.value.getMaxScaleOnAxis(), lessThan(enlargedScale));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'zoom updates both scroll ranges and keeps all of the tree reachable',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer(
        (_) async => [
          const GenealogyRelative(
            id: 'partner-link',
            relativeAnimalId: 'partner',
            name: 'Pareja',
            relationship: GenealogyRelationship.partner,
          ),
          for (var index = 0; index < 12; index++)
            GenealogyRelative(
              id: 'child-$index',
              relativeAnimalId: 'child-$index',
              name: 'Cría $index',
              relationship: GenealogyRelationship.child,
              familyPartnerId: 'partner',
            ),
        ],
      );
      await openTree(tester, repository);
      ScrollController scroll(String key) => tester
          .widget<SingleChildScrollView>(find.byKey(Key(key)))
          .controller!;
      final horizontal = scroll('genealogy-horizontal-scroll');
      final vertical = scroll('genealogy-vertical-scroll');
      final originalWidth = horizontal.position.maxScrollExtent;
      final originalHeight = vertical.position.maxScrollExtent;
      genealogyZoom(tester).value = Matrix4.diagonal3Values(3, 3, 3);
      await tester.pumpAndSettle();
      expect(horizontal.position.maxScrollExtent, greaterThan(originalWidth));
      expect(vertical.position.maxScrollExtent, greaterThan(originalHeight));
      final viewport = tester.getRect(find.byType(RefreshIndicator));
      await tester.dragFrom(viewport.center, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(horizontal.offset, greaterThan(0));
      await tester.dragFrom(viewport.center, const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(vertical.offset, greaterThan(0));
      horizontal.jumpTo(horizontal.position.maxScrollExtent);
      vertical.jumpTo(vertical.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final children =
          [for (var index = 0; index < 12; index++) animalNode('Cría $index')]
            ..sort(
              (a, b) =>
                  tester.getCenter(a).dx.compareTo(tester.getCenter(b).dx),
            );
      expect(tester.getRect(children.last).overlaps(viewport), isTrue);
      await tester.tap(find.byIcon(Icons.fit_screen_rounded));
      await tester.pumpAndSettle();
      expect(horizontal.offset, 0);
      expect(vertical.offset, 0);
      genealogyZoom(tester).value = Matrix4.diagonal3Values(2, 2, 2);
      await tester.pumpAndSettle();
      await tester.dragFrom(viewport.center, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(horizontal.offset, greaterThan(0));
      await tester.dragFrom(viewport.center, const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(vertical.offset, greaterThan(0));
    },
  );

  testWidgets('shares a two-child branch during separate parent approvals', (
    tester,
  ) async {
    final repository = _Repository();
    const animals = {
      'father': 'Papá',
      'mother': 'Mamá',
      'negro': 'Negro',
      'milu': 'Milu',
    };
    GenealogyRelative member(
      String id,
      GenealogyRelationship relationship, {
      List<String>? parentIds,
      DateTime? birthDate,
      bool pending = false,
    }) => GenealogyRelative(
      id: pending ? 'request-$id' : id,
      relativeAnimalId: id,
      name: animals[id]!,
      relationship: relationship,
      parentIds: parentIds,
      birthDate: birthDate,
      familyBranchId: 'family',
      pending: pending,
    );

    List<Offset>? expectedPositions;
    for (var approved = 0; approved <= 2; approved++) {
      final children = [
        for (final (index, id) in ['negro', 'milu'].indexed)
          member(
            id,
            GenealogyRelationship.child,
            parentIds: ['father', if (index < approved) 'mother'],
            birthDate: index == 0
                ? DateTime(2021, 12, 9)
                : DateTime(2024, 11, 22),
          ),
      ];
      final pending = [
        for (final child in children.skip(approved))
          member(
            child.relativeAnimalId!,
            GenealogyRelationship.child,
            pending: true,
          ),
      ];
      PersistentGenealogyBranch branch({required bool includeRequests}) =>
          PersistentGenealogyBranch(
            id: 'family',
            revision: '$approved',
            root: member('father', GenealogyRelationship.parent),
            partner: member('mother', GenealogyRelationship.partner),
            children: children,
            pendingChildren: includeRequests ? pending : const [],
          );

      List<(Offset, Offset)>? expectedLines;
      for (final viewer in animals.entries) {
        when(
          () => repository.tree(viewer.key),
        ).thenAnswer((_) async => [if (viewer.key == 'father') ...pending]);
        when(() => repository.familyBranches(viewer.key)).thenAnswer(
          (_) async => [
            branch(includeRequests: ['father', 'mother'].contains(viewer.key)),
          ],
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await openTree(
          tester,
          repository,
          animal: AnimalModel(
            id: viewer.key,
            name: viewer.value,
            code: 'AR-F010',
            family: 'Felino',
            species: 'CAT',
          ),
        );

        final origin = tester.getCenter(animalNode('Papá'));
        final positions = [
          for (final name in animals.values)
            tester.getCenter(animalNode(name)) - origin,
        ];
        expectedPositions ??= positions;
        expect(positions, expectedPositions);
        expect(find.text('Prog. 2'), findsNothing);
        expect(find.text('Confirmación pendiente'), findsNothing);
        final active =
            tester.widget(
                  find.byWidgetPredicate(
                    (widget) =>
                        widget.runtimeType.toString() == '_GenealogyCircle' &&
                        (widget as dynamic).root == true,
                  ),
                )
                as dynamic;
        expect(active.label, viewer.value);

        final drawing = tester.widget<CustomPaint>(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter?.runtimeType.toString() == '_GenealogyLines',
          ),
        );
        final lines =
            (drawing.painter as dynamic).lines as List<(Offset, Offset)>;
        expectedLines ??= lines;
        expect(lines, expectedLines);
        final (father, mother) = lines.first;
        final middle = (father + mother) / 2;
        final childStems = lines
            .where((line) => line.$1.dy == father.dy && line.$2.dy > father.dy)
            .toList();
        expect(childStems.map((line) => line.$1), [
          for (var index = 0; index < 2; index++)
            index < approved ? middle : father,
        ]);
      }
    }
  });

  testWidgets('keeps the remaining parent on the right after deletion', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    di.sl.registerSingleton(await SharedPreferences.getInstance());
    addTearDown(() => di.sl.unregister<SharedPreferences>());
    final repository = _Repository();
    const animal = AnimalModel(
      id: 'root',
      name: 'Ternero 2',
      code: 'AR-B032',
      family: 'Bovino',
      species: 'BOVINE',
      ownerId: 'tutor',
    );
    const father = GenealogyRelative(
      id: 'father',
      relativeAnimalId: 'father',
      name: 'Toro 2',
      relationship: GenealogyRelationship.father,
    );
    const mother = GenealogyRelative(
      id: 'mother',
      relativeAnimalId: 'mother',
      name: 'Vaca 2',
      relationship: GenealogyRelationship.mother,
      sex: 'FEMALE',
    );
    var removed = false;
    when(
      () => repository.tree('root'),
    ).thenAnswer((_) async => [if (!removed) father, mother]);
    when(() => repository.familyBranches('root')).thenAnswer(
      (_) async => [
        PersistentGenealogyBranch(
          id: 'family',
          revision: removed ? '2' : '1',
          root: removed ? mother : father,
          partner: removed ? null : mother,
          children: [
            GenealogyRelative(
              id: 'root',
              relativeAnimalId: 'root',
              name: 'Ternero 2',
              relationship: GenealogyRelationship.child,
              parentIds: [if (!removed) 'father', 'mother'],
            ),
          ],
        ),
      ],
    );
    when(
      () => repository.removeBranchMember(
        'root',
        'family',
        'father',
        GenealogyRelationship.parent,
        any(),
      ),
    ).thenAnswer((_) async => removed = true);
    await openTree(tester, repository, animal: animal);
    final cow = find.text('Vaca 2');
    expect(
      tester.getCenter(find.text('Toro 2')).dx,
      lessThan(tester.getCenter(cow).dx),
    );
    await tester.tap(configuredTooltip('Opciones de Toro 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
    await tester.pumpAndSettle();
    final vacant = find.text('Prog. 1');
    expect(tester.getCenter(vacant).dx, lessThan(tester.getCenter(cow).dx));
    expect(find.text('Prog. 2'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await openTree(tester, repository, animal: animal);
    expect(tester.getCenter(vacant).dx, lessThan(tester.getCenter(cow).dx));

    await tester.tap(vacant);
    await tester.pumpAndSettle();
    expect(find.text('Eliminar'), findsNothing);
    await tester.tap(find.text('Agregar detalles'));
    await tester.pumpAndSettle();
    final female = find.widgetWithText(
      CustomRadioButton<GenealogySex>,
      'Hembra',
    );
    await tester.ensureVisible(female);
    await tester.tap(female);
    await tester.pumpAndSettle();
    final lockedFemale = tester.widget<CustomRadioButton<GenealogySex>>(female);
    expect(lockedFemale.groupValue, GenealogySex.male);
    expect(lockedFemale.onChanged, isNull);

    registerFallbackValue(const GenealogyMemberInput.registered('fallback'));
    final attempts = <(String, String, DateTime?, GenealogySex?)>[];
    when(
      () => repository.addBranchMember(
        'root',
        'family',
        any(),
        any(),
        partner: true,
        childAnimalId: 'root',
      ),
    ).thenAnswer((call) async {
      final details =
          (call.positionalArguments[2] as GenealogyMemberInput).manual!;
      attempts.add((
        call.positionalArguments[3] as String,
        details.name,
        details.birthDate,
        details.sex,
      ));
      if (attempts.length == 1) {
        throw const ApiException(message: 'Sin conexión');
      }
      throw GenealogyWriteFailure.parentageApprovalUnverified;
    });
    await tester.enterText(find.byType(EditableText).first, 'Pelusa');
    tester
        .widget<CustomDateField>(find.byType(CustomDateField).first)
        .onChanged!(DateTime(2020));
    await tester.pump();
    final save = find.text('Guardar');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(attempts, hasLength(2));
    expect(attempts.last, attempts.first);
    expect(
      find.textContaining('No se pudo verificar la aprobación'),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.byType(GenealogyRelativeForm))).pop();
    await tester.pumpAndSettle();
    expect(tester.getCenter(vacant).dx, lessThan(tester.getCenter(cow).dx));
    expect(find.text('Pelusa'), findsNothing);
  });

  testWidgets('shows the registered profile age only in the genealogy detail', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer(
      (_) async => const [
        GenealogyRelative(
          id: 'link',
          relativeAnimalId: 'eithan',
          name: 'Eithan',
          code: 'AR-C075',
          relationship: GenealogyRelationship.partner,
        ),
      ],
    );
    when(() => repository.findAnimal('root', 'AR-C075')).thenAnswer(
      (_) async => const GenealogyCandidate(
        id: 'eithan',
        name: 'Eithan',
        code: 'AR-C075',
        sameOwner: false,
        unknownBirthDate: true,
        approximateAgeMinMonths: 12,
        approximateAgeMaxMonths: 36,
        sex: 'MALE',
      ),
    );
    await openTree(tester, repository);
    expect(find.text('1-3 años'), findsNothing);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Eithan',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver detalles'));
    await tester.pumpAndSettle();
    expect(find.text('Edad aproximada'), findsOneWidget);
    expect(find.text('1-3 años'), findsOneWidget);
  });

  testWidgets('opens a shared manual child using the viewers branch', (
    tester,
  ) async {
    final repository = _Repository();
    final birth = DateTime(2020, 5, 18);
    final death = DateTime(2024, 7, 9);
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    when(() => repository.familyBranches('root')).thenAnswer(
      (_) async => [
        PersistentGenealogyBranch(
          id: 'shared',
          root: const GenealogyRelative(
            id: 'creator',
            relativeAnimalId: 'creator',
            name: 'Matías',
            relationship: GenealogyRelationship.partner,
          ),
          partner: const GenealogyRelative(
            id: 'root',
            relativeAnimalId: 'root',
            name: 'Thor',
            relationship: GenealogyRelationship.partner,
          ),
          children: [
            GenealogyRelative(
              id: 'child',
              name: 'Cría',
              relationship: GenealogyRelationship.child,
              isManual: true,
              familyBranchId: 'shared',
              treeAnimalId: 'creator',
              birthDate: birth,
            ),
          ],
          revision: '1',
        ),
      ],
    );
    when(
      () => repository.manualDetails('root', 'child', familyBranchId: 'shared'),
    ).thenAnswer(
      (_) async => (
        relative: GenealogyRelative(
          id: 'child',
          name: 'Cría',
          relationship: GenealogyRelationship.child,
          isManual: true,
          readOnly: true,
          treeAnimalId: 'creator',
          birthDate: birth,
          deathDate: death,
          sex: 'FEMALE',
          isAlive: false,
          tutorName: 'Lorena Villa',
        ),
        photoValidity: const Duration(seconds: 30),
      ),
    );
    await openTree(tester, repository);
    final child = find.bySemanticsLabel('Cría').first;
    verify(
      () => repository.manualDetails('root', 'child', familyBranchId: 'shared'),
    ).called(1);
    final locale = MaterialLocalizations.of(tester.element(child));
    expect(find.text(locale.formatShortDate(birth)), findsNothing);
    await tester.tap(child);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver detalles'));
    await tester.pumpAndSettle();
    expect(find.text('Fecha de nacimiento'), findsOneWidget);
    expect(find.text('Hembra'), findsOneWidget);
    expect(find.byType(GenealogyRegisteredDetail), findsOneWidget);
    expect(find.text('Mayo 18, 2020'), findsOneWidget);
    expect(find.text('Julio 9, 2024 (4 años)'), findsOneWidget);
    expect(find.text('ID AnimalRecord'), findsOneWidget);
    expect(find.text('Nombre del Tutor'), findsOneWidget);
    expect(find.text('Lorena Villa'), findsOneWidget);
    expect(find.text('Animal no registrado en Animal Record'), findsOneWidget);
    expect(find.text('Guardar cambios'), findsNothing);
    expect(find.byType(AnimalPhotoEditButton), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    verify(
      () => repository.manualDetails('root', 'child', familyBranchId: 'shared'),
    ).called(2);
    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
  });

  testWidgets('aligns the genealogy close icon with the standard modal', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    await openTree(tester, repository);
    final closeIcon = find.byIcon(Icons.close);
    final genealogyClose = tester.getRect(closeIcon);
    expect(configuredTooltip('Cerrar'), findsNothing);
    expect(tester.widget<Icon>(closeIcon).semanticLabel, 'Cerrar');
    expect(
      tester
          .widget<GenealogyPageLayout>(find.byType(GenealogyPageLayout))
          .showHeaderShadow,
      isTrue,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: ModalPageLayout(
          title: 'Subir archivo',
          fixedTitle: true,
          fixedHeaderHeight: 126,
          bottomChild: SizedBox.shrink(),
          child: SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(closeIcon), genealogyClose);
  });

  testWidgets('shows the root without a visible name or birth date', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    await openTree(
      tester,
      repository,
      animal: const AnimalModel(
        id: 'root',
        name: 'Thor',
        code: 'AR-F001',
        family: 'Felino',
        species: 'CAT',
        birthdate: '2017-10-10',
      ),
    );
    expect(find.text('Thor - AR-F001', findRichText: true), findsOneWidget);
    expect(find.text('Thor'), findsOneWidget);
    expect(find.textContaining('Oct 10, 2017'), findsNothing);
    expect(configuredTooltip('Agregar parentesco de Thor'), findsOneWidget);
    final message = find.text(
      'Toca el "+" de Thor para empezar a llenar su árbol generacional',
    );
    expect(
      tester.widget<Text>(message).style,
      AppTypography.body4.copyWith(color: AppColors.greyMedio),
    );
  });

  const motherRole = GenealogyRelationship.mother;
  const fatherRole = GenealogyRelationship.father;
  for (final (role, ownsChild, ownsParent, parentSex) in [
    (motherRole, true, true, 'Hembra'),
    (motherRole, true, false, 'Hembra'),
    (motherRole, false, true, 'Hembra'),
    (motherRole, false, true, 'Macho'),
    (motherRole, false, false, 'Hembra'),
    (fatherRole, true, true, 'Macho'),
    (fatherRole, true, false, 'Macho'),
    (fatherRole, false, true, 'Macho'),
    (fatherRole, false, true, 'Hembra'),
  ]) {
    testWidgets(
      'adds ${role.name} from an existing branch (child: $ownsChild, parent: $ownsParent, sex: $parentSex)',
      (tester) async {
        final isFather = role == fatherRole;
        final parentName = isFather ? 'Simba' : 'Luna';
        final existingRole = isFather ? motherRole : fatherRole;
        const childId = '11111111-1111-4111-8111-111111111111';
        const parentId = '22222222-2222-4222-8222-222222222222';
        if (!ownsChild && ownsParent) {
          final animalLookup = _GetAnimalById();
          when(() => animalLookup(parentId)).thenAnswer(
            (_) async => Right(
              AnimalEntity(
                id: parentId,
                name: parentName,
                code: 'AR-F020',
                species: 'CAT',
                breed: '',
                sex: parentSex,
                reproductiveStatus: '',
                hasChip: false,
                isAssociationMember: false,
                temperament: const [],
                diagnosis: const [],
                ownerId: '',
              ),
            ),
          );
          di.sl.registerSingleton<GetAnimalByIdUseCase>(animalLookup);
          addTearDown(() => di.sl.unregister<GetAnimalByIdUseCase>());
        }
        const requestId = '33333333-3333-4333-8333-333333333333';
        const requests = '/animal-genealogy/requests';
        const childLinks = '/animals/$childId/genealogy/registered-links';
        const parentLinks = '/animals/$parentId/genealogy/registered-links';
        final direct = ownsChild && ownsParent;
        var sent = false;
        var accepted = false;
        final attempts = <RequestOptions>[];
        final readLinks = <String>[];
        const rootParent = {'id': 'root', 'code': 'AR-F001', 'name': 'Thor'};
        const child = {
          'id': childId,
          'code': 'AR-F010',
          'name': 'Mango',
          'species': 'CAT',
        };
        final parent = {
          'id': parentId,
          'code': 'AR-F020',
          'name': parentName,
          'species': 'CAT',
        };
        Map<String, dynamic> link(
          String id,
          Map<String, String> animal,
          String relationship,
        ) => {
          'id': id,
          'relativeAnimalId': animal['id'],
          'animal': animal,
          'relationship': relationship,
        };
        Map<String, dynamic> participant(Map<String, String> animal) => {
          ...animal,
          'animalId': animal['id'],
        };
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                final path = options.path;
                Map<String, dynamic> data = {'items': []};
                var status = 200;
                if (options.method == 'POST') {
                  if (path == '$requests/$requestId/decision') {
                    expectSync(options.data, {'decision': 'ACCEPT'});
                    expectSync(
                      options.headers['Authorization'],
                      'Bearer tutor-receptor-prueba',
                    );
                    accepted = true;
                    data = {
                      'id': requestId,
                      'status': 'ACCEPTED',
                      'direction': 'INCOMING',
                      'relationship': ownsChild ? role.apiValue : 'CHILD',
                      'source': participant(ownsChild ? child : parent),
                      'target': participant(ownsChild ? parent : child),
                    };
                  } else {
                    attempts.add(options);
                    expectSync(path, direct ? childLinks : requests);
                    expectSync(options.data, {
                      if (!direct) 'animalId': ownsChild ? childId : parentId,
                      'relativeAnimalId': ownsChild ? parentId : childId,
                      'relationship': ownsChild ? role.apiValue : 'CHILD',
                    });
                    if (!direct) {
                      expectSync(
                        options.headers['Idempotency-Key'],
                        matches(
                          RegExp(
                            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
                          ),
                        ),
                      );
                    }
                    status = sent ? 200 : 201;
                    sent = true;
                    accepted = direct;
                    if (!direct && ownsChild && attempts.length == 1) {
                      handler.reject(
                        DioException(
                          requestOptions: options,
                          type: DioExceptionType.receiveTimeout,
                        ),
                      );
                      return;
                    }
                    data = direct
                        ? link('parent-link', parent, role.apiValue)
                        : {'status': 'PENDING'};
                  }
                } else if (path == '/animals/root/genealogy/registered-links') {
                  data = {
                    'items': [
                      {
                        ...link('child-link', child, 'CHILD'),
                        'familyBranchId': 'blue-family',
                      },
                    ],
                  };
                } else if (path == childLinks || path == parentLinks) {
                  readLinks.add(path);
                  data = {
                    'items': [
                      if (path == childLinks)
                        link(
                          'first-parent-link',
                          rootParent,
                          existingRole.apiValue,
                        ),
                      if (accepted && path == childLinks)
                        link('parent-link', parent, role.apiValue),
                      if (accepted && path == parentLinks)
                        link('parent-link', child, 'CHILD'),
                    ],
                  };
                } else if (path == requests && sent && !direct) {
                  data = {
                    'items': [
                      {
                        'id': requestId,
                        'status': accepted ? 'ACCEPTED' : 'PENDING',
                        'relationship': ownsChild ? role.apiValue : 'CHILD',
                        'source': participant(ownsChild ? child : parent),
                        'target': participant(ownsChild ? parent : child),
                      },
                    ],
                  };
                } else if (path.endsWith('/registered-animals')) {
                  if (options.queryParameters.containsKey('q')) {
                    expectSync(
                      path,
                      '/animals/${ownsChild ? childId : 'root'}/genealogy/registered-animals',
                    );
                    expectSync(options.queryParameters, {'q': 'AR-F02'});
                    data = {
                      'items': [
                        {...parent, 'sameOwner': ownsParent},
                      ],
                    };
                  } else {
                    data = options.queryParameters['code'] == child['code']
                        ? {...child, 'sameOwner': ownsChild}
                        : {...parent, 'sameOwner': ownsParent};
                  }
                }
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: status,
                    data: data,
                  ),
                );
              },
            ),
          );
        final repository = AnimalGenealogyRepositoryImpl(
          ApiClient(
            dio: dio,
            logger: Logger(level: Level.off),
          ),
          _Media(),
        );
        await openTree(
          tester,
          repository,
          animal: AnimalModel(
            id: 'root',
            name: 'Thor',
            code: 'AR-F001',
            family: 'Felino',
            species: 'CAT',
            sex: isFather ? 'Hembra' : 'Macho',
          ),
        );
        await tester.tap(find.text('Pareja 1'));
        await tester.pumpAndSettle();
        final search = find.widgetWithText(ListTile, 'Buscar ID');
        final details = find.widgetWithText(ListTile, 'Agregar detalles');
        expect(tester.widget<ListTile>(search).enabled, isTrue);
        expect(tester.widget<ListTile>(details).enabled, ownsChild);
        expect(find.text('Asociar cría a esta rama'), findsNothing);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text('Buscar ID del padre'), findsNothing);
        expect(find.text('Buscar ID de la madre'), findsNothing);
        expect(
          find.text('${isFather ? 'Padre' : 'Madre'} de Mango'),
          findsOneWidget,
        );
        await tester.enterText(find.byType(EditableText), 'F02');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.text(parentName));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agregar'));
        await tester.pumpAndSettle();
        if (!ownsChild && !ownsParent) {
          expect(attempts, isEmpty);
          expect(
            find.textContaining(
              'La cría y la madre pertenecen a otros tutores',
            ),
            findsOneWidget,
          );
          return;
        }
        if (!ownsChild && parentSex != (isFather ? 'Macho' : 'Hembra')) {
          expect(attempts, isEmpty);
          expect(
            find.text(
              isFather
                  ? 'El animal seleccionado debe ser macho para registrarlo como padre.'
                  : 'El animal seleccionado debe ser hembra para registrarlo como madre.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          return;
        }
        if (!direct && ownsChild) {
          expect(
            find.text('No se pudo guardar el parentesco. Intenta de nuevo.'),
            findsOneWidget,
          );
          await tester.tap(find.text('Agregar'));
          await tester.pumpAndSettle();
          expect(attempts, hasLength(2));
          expect(
            attempts.last.headers['Idempotency-Key'],
            attempts.first.headers['Idempotency-Key'],
          );
        } else {
          expect(attempts, hasLength(1));
        }
        expect(find.text('Mango'), findsOneWidget);
        if (!direct) {
          expect(
            find.descendant(
              of: find
                  .ancestor(
                    of: find.text(parentName),
                    matching: find.byType(Column),
                  )
                  .first,
              matching: find.text('Confirmación pendiente'),
            ),
            findsOneWidget,
          );
          final receiver = Dio(
            BaseOptions(
              headers: {'Authorization': 'Bearer tutor-receptor-prueba'},
            ),
          )..interceptors.add(dio.interceptors.last);
          final receivingRepository = AnimalGenealogyRepositoryImpl(
            ApiClient(
              dio: receiver,
              logger: Logger(level: Level.off),
            ),
            _Media(),
          );
          final decision = receivingRepository.decide(requestId, accept: true);
          await tester.pumpAndSettle();
          await decision;
        } else {
          final replay = repository.link(
            childId,
            GenealogyCandidate(
              species: 'CAT',
              id: parentId,
              name: parentName,
              code: 'AR-F020',
              sameOwner: true,
            ),
            role,
            'direct-retry',
          );
          await tester.pumpAndSettle();
          await replay;
          expect(attempts, hasLength(2));
        }
        final refresh = tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh();
        await tester.pumpAndSettle();
        await refresh;
        expect(find.text(parentName), findsOneWidget);
        expect(
          find.descendant(
            of: find
                .ancestor(
                  of: find.text(parentName),
                  matching: find.byType(Column),
                )
                .first,
            matching: find.text('Confirmación pendiente'),
          ),
          findsNothing,
        );
        expect(find.text('Pareja 1'), findsNothing);
        expect(readLinks, contains(ownsChild ? childLinks : parentLinks));
        if (!ownsChild) expect(readLinks, isNot(contains(childLinks)));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      },
    );
  }

  for (final fromChild in [false, true]) {
    for (final pending in [false, true]) {
      testWidgets(
        'manual second parent shares siblings (child: $fromChild, pending: $pending)',
        (tester) async {
          final repository = _Repository();
          const children = [
            GenealogyRelative(
              id: 'child',
              relativeAnimalId: 'child',
              name: 'Pelos',
              relationship: GenealogyRelationship.child,
              parentIds: ['root'],
            ),
            GenealogyRelative(
              id: 'sibling',
              relativeAnimalId: 'sibling',
              name: 'Luna',
              relationship: GenealogyRelationship.child,
              parentIds: ['root'],
            ),
          ];
          final viewer = fromChild ? 'child' : 'root';
          var saved = false;
          PersistentGenealogyBranch family() => PersistentGenealogyBranch(
            id: 'family',
            revision: saved ? '2' : '1',
            root: const GenealogyRelative(
              id: 'root',
              relativeAnimalId: 'root',
              name: 'Silvestre',
              relationship: GenealogyRelationship.partner,
            ),
            children: children,
          );
          when(() => repository.tree(viewer)).thenAnswer((_) async => []);
          when(
            () => repository.familyBranches(viewer),
          ).thenAnswer((_) async => [family()]);
          registerFallbackValue(
            const GenealogyMemberInput.registered('fallback'),
          );
          when(
            () => repository.addBranchMember(
              viewer,
              'family',
              any(),
              any(),
              partner: true,
              childAnimalId: 'child',
            ),
          ).thenAnswer((call) async {
            saved = true;
            final member = call.positionalArguments[2] as GenealogyMemberInput;
            expect(member.manual!.name, 'Athena');
            final parent = GenealogyRelative(
              id: 'manual-parent',
              name: 'Athena',
              isManual: true,
              pending: pending,
              treeAnimalId: viewer,
              relationship: GenealogyRelationship.partner,
            );
            return PersistentGenealogyBranch(
              id: 'family',
              root: family().root,
              children: children,
              revision: '2',
              partner: pending ? null : parent,
              pendingPartner: pending ? parent : null,
            );
          });
          await openTree(
            tester,
            repository,
            animal: AnimalModel(
              id: viewer,
              name: fromChild ? 'Pelos' : 'Silvestre',
              code: 'AR-F001',
              family: 'Felino',
              species: 'CAT',
            ),
          );
          await tester.tap(find.text(fromChild ? 'Prog. 2' : 'Pareja 1'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Agregar detalles'));
          await tester.pumpAndSettle();
          final form = tester.widget<GenealogyRelativeForm>(
            find.byType(GenealogyRelativeForm),
          );
          final result = await form.saveManual!(
            const ManualGenealogyRelative(
              name: 'Athena',
              relationship: GenealogyRelationship.partner,
              sex: GenealogySex.female,
              isAlive: true,
            ),
            'intent',
          );
          expect(result?.id, pending ? isNull : 'manual-parent');
          expect(result?.animalId, pending ? isNull : viewer);
          verify(
            () => repository.addBranchMember(
              viewer,
              'family',
              any(),
              'intent',
              partner: true,
              childAnimalId: 'child',
            ),
          ).called(1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'adds manual parent details from a blue slot on an owned registered child',
    (tester) async {
      final repository = _Repository();
      registerFallbackValue(
        const ManualGenealogyRelative(
          name: '',
          relationship: motherRole,
          sex: GenealogySex.female,
          isAlive: true,
        ),
      );
      final parents = <GenealogyRelative>[
        const GenealogyRelative(
          id: 'father-link',
          name: 'Thor',
          relationship: fatherRole,
          relativeAnimalId: 'root',
        ),
      ];
      when(() => repository.tree('root')).thenAnswer(
        (_) async => const [
          GenealogyRelative(
            id: 'child-link',
            name: 'Mango',
            relationship: GenealogyRelationship.child,
            relativeAnimalId: 'child',
            code: 'AR-F002',
          ),
        ],
      );
      when(() => repository.findAnimal('root', 'AR-F002')).thenAnswer(
        (_) async => const GenealogyCandidate(
          species: 'CAT',
          id: 'child',
          name: 'Mango',
          code: 'AR-F002',
          sameOwner: true,
        ),
      );
      when(
        () => repository.tree('child'),
      ).thenAnswer((_) async => List.of(parents));
      when(() => repository.createManual('child', any(), any())).thenAnswer((
        call,
      ) async {
        final fields = call.positionalArguments[1] as ManualGenealogyRelative;
        expect(fields.anchorId, isNull);
        expect(fields.relationship, motherRole);
        expect(fields.sex, GenealogySex.female);
        parents.add(
          GenealogyRelative(
            id: 'manual-mother',
            name: fields.name,
            relationship: fields.relationship,
            sex: 'FEMALE',
            isManual: true,
          ),
        );
        return 'manual-mother';
      });

      await openTree(tester, repository);
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GenealogyRelativeForm>(find.byType(GenealogyRelativeForm))
            .title,
        'Pareja 1',
      );
      await tester.enterText(find.byType(EditableText).first, 'Alba');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja 1'), findsNothing);
      expect(find.text('Alba'), findsOneWidget);
      expect(parents.map((parent) => parent.id), [
        'father-link',
        'manual-mother',
      ]);
      verifyNever(() => repository.createManual('root', any(), any()));
    },
  );

  test(
    'sends the manual contract, replays the same intent and reads saved IDs',
    () async {
      final saved = <Map<String, dynamic>>[];
      final keys = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.method == 'GET') {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'items': options.path == '/animals/root/genealogy'
                          ? saved
                          : [],
                    },
                  ),
                );
                return;
              }
              expect(options.path, '/animals/root/genealogy/manual-relatives');
              final data = Map<String, dynamic>.from(options.data as Map);
              final key = options.headers['Idempotency-Key'] as String;
              final previous = keys.indexOf(key);
              final id = previous == -1
                  ? 'relative-${saved.length + 1}'
                  : saved[previous]['id'];
              if (previous == -1) {
                keys.add(key);
                saved.add({...data, 'id': id});
              } else {
                expect({...data, 'id': id}, saved[previous]);
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: previous == -1 ? 201 : 200,
                  data: {'id': id},
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      final partner = ManualGenealogyRelative(
        name: 'Alba',
        relationship: GenealogyRelationship.partner,
        sex: GenealogySex.female,
        birthDate: DateTime(2020, 5, 18),
        isAlive: true,
      );
      final partnerId = await repository.createManual('root', partner, 'key-1');
      final child = ManualGenealogyRelative(
        name: 'Pino',
        relationship: GenealogyRelationship.child,
        familyPartnerId: partnerId,
        sex: GenealogySex.male,
        birthDate: DateTime(2026, 10, 15),
        isAlive: true,
      );
      final childId = await repository.createManual('root', child, 'key-2');
      expect(await repository.createManual('root', child, 'key-2'), childId);
      const singleParentChild = ManualGenealogyRelative(
        name: 'Nube',
        relationship: GenealogyRelationship.child,
        sex: GenealogySex.male,
        approximateAge: (0, 6),
        isAlive: true,
      );
      final singleParentChildId = await repository.createManual(
        'root',
        singleParentChild,
        'key-3',
      );
      final mother = ManualGenealogyRelative(
        name: 'Luna',
        relationship: GenealogyRelationship.mother,
        anchorId: singleParentChildId,
        sex: GenealogySex.female,
        isAlive: true,
      );
      final motherId = await repository.createManual('root', mother, 'key-4');
      expect(await repository.createManual('root', mother, 'key-4'), motherId);
      expect(saved, [
        {
          'id': partnerId,
          'name': 'Alba',
          'relationship': 'PARTNER',
          'sex': 'FEMALE',
          'birthDate': '2020-05-18',
          'isAlive': true,
        },
        {
          'id': childId,
          'name': 'Pino',
          'relationship': 'CHILD',
          'familyPartnerId': partnerId,
          'sex': 'MALE',
          'birthDate': '2026-10-15',
          'isAlive': true,
        },
        {
          'id': singleParentChildId,
          'name': 'Nube',
          'relationship': 'CHILD',
          'sex': 'MALE',
          'unknownBirthDate': true,
          'approximateAgeMinMonths': 0,
          'approximateAgeMaxMonths': 6,
          'isAlive': true,
        },
        {
          'id': motherId,
          'name': 'Luna',
          'relationship': 'MOTHER',
          'anchorId': singleParentChildId,
          'sex': 'FEMALE',
          'isAlive': true,
        },
      ]);
      final tree = await repository.tree('root');
      expect(tree.map((relative) => relative.id), [
        partnerId,
        childId,
        singleParentChildId,
        motherId,
      ]);
      expect(
        tree.singleWhere((relative) => relative.id == childId).familyPartnerId,
        partnerId,
      );
      expect(
        tree.singleWhere((relative) => relative.id == motherId).anchorId,
        singleParentChildId,
      );
    },
  );

  testWidgets(
    'exact lookup shows death status and age while suggestions stay previews',
    (tester) async {
      final repository = _Repository();
      final dated = GenealogyCandidate(
        species: 'CAT',
        id: 'mango',
        name: 'Mango',
        code: 'AR-F012',
        sameOwner: false,
        isAlive: false,
        birthDate: DateTime(2017, 10, 10),
        deathDate: DateTime(2025, 10, 9),
      );
      const undated = GenealogyCandidate(
        species: 'CAT',
        id: 'pino',
        name: 'Pino',
        code: 'AR-F013',
        sameOwner: false,
        isAlive: false,
      );
      when(
        () => repository.suggestAnimals('root', any()),
      ).thenAnswer((_) async => [dated, undated]);
      when(
        () => repository.findAnimal('root', dated.code),
      ).thenAnswer((_) async => dated);
      when(
        () => repository.findAnimal('root', undated.code),
      ).thenAnswer((_) async => undated);
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRelativeForm(
            animal: _animal,
            repository: repository,
            relationship: GenealogyRelationship.child,
            title: 'Cría',
            searchById: true,
          ),
        ),
      );
      final input = find.byType(EditableText);
      await tester.enterText(input, 'F012');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Mango'), findsOneWidget);
      expect(find.text('Fallecido'), findsNothing);
      await tester.tap(find.text('Mango'));
      await tester.pumpAndSettle();
      expect(find.text('Fallecido'), findsOneWidget);
      expect(find.text('Octubre 9, 2025'), findsOneWidget);
      expect(find.text('Edad al fallecer: 7 años'), findsOneWidget);
      final add = find.widgetWithText(ElevatedButton, 'Agregar');
      expect(tester.widget<ElevatedButton>(add).onPressed, isNotNull);
      await tester.tap(find.text('Mango'));
      await tester.pumpAndSettle();
      expect(find.text('Fallecido'), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
      await tester.enterText(input, 'F013');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Pino'), findsOneWidget);
      expect(find.text('Fallecido'), findsOneWidget);
      expect(find.textContaining('Edad al fallecer'), findsNothing);
      await tester.tap(find.text('Pino'));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(add).onPressed, isNotNull);
      await tester.tap(find.text('Pino'));
      await tester.pumpAndSettle();
      expect(find.text('Pino'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
    },
  );

  for (final (sex, message) in [
    (
      'MALE',
      'El animal seleccionado debe ser hembra para registrarlo como madre.',
    ),
    (
      'FEMALE',
      'El animal seleccionado debe ser macho para registrarlo como padre.',
    ),
  ]) {
    for (final role in [
      GenealogyRelationship.partner,
      GenealogyRelationship.parent,
    ]) {
      testWidgets('$role shows the missing parent for registered $sex', (
        tester,
      ) async {
        final repository = _Repository();
        final candidate = GenealogyCandidate(
          species: 'CAT',
          id: 'candidate',
          name: 'Rayo',
          code: 'AR-F002',
          sameOwner: true,
          sex: sex,
        );
        when(
          () => repository.suggestAnimals('root', 'AR-F002'),
        ).thenAnswer((_) async => [candidate]);
        await tester.pumpWidget(
          MaterialApp(
            home: GenealogyRelativeForm(
              animal: AnimalModel(
                id: 'root',
                name: 'Max',
                code: 'AR-F001',
                family: 'Felino',
                species: 'CAT',
                sex: role == GenealogyRelationship.partner ? sex : '',
              ),
              repository: repository,
              relationship: role,
              coParent: role == GenealogyRelationship.parent
                  ? GenealogyRelative(
                      id: 'existing',
                      name: 'Nina',
                      relationship: GenealogyRelationship.parent,
                      sex: sex,
                    )
                  : null,
              title: 'Progenitor 2',
              searchById: true,
            ),
          ),
        );
        await tester.enterText(find.byType(EditableText), 'F002');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.info_outline));
        await tester.pumpAndSettle();
        expect(find.text(message, findRichText: true), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
        final add = find.widgetWithText(ElevatedButton, 'Agregar');
        expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
      });
    }
  }

  for (final (role, sex, birth, error) in [
    (GenealogyRelationship.partner, 'FEMALE', '2021-01-01', null),
    (
      GenealogyRelationship.child,
      'FEMALE',
      '2021-01-01',
      'No puedes seleccionar este animal porque ya existe una pareja del mismo sexo vinculada.',
    ),
    (
      GenealogyRelationship.father,
      'FEMALE',
      '2019-01-01',
      'El animal seleccionado debe ser macho para registrarlo como padre.',
    ),
    (
      GenealogyRelationship.mother,
      'MALE',
      '2019-01-01',
      'El animal seleccionado debe ser hembra para registrarlo como madre.',
    ),
    (
      GenealogyRelationship.parent,
      'FEMALE',
      '2021-01-01',
      'El progenitor debe haber nacido antes que la cría.',
    ),
    (
      GenealogyRelationship.parent,
      'MALE',
      '2020-01-01',
      'El progenitor debe haber nacido antes que la cría.',
    ),
    (GenealogyRelationship.parent, 'MALE', '2019-01-01', null),
    (GenealogyRelationship.parent, 'FEMALE', '2019-12-31', null),
    (
      GenealogyRelationship.parent,
      'FEMALE',
      'estimated',
      'El progenitor debe haber nacido antes que la cría.',
    ),
    (GenealogyRelationship.parent, 'MALE', null, null),
    (GenealogyRelationship.sibling, 'MALE', '2020-01-01', null),
  ]) {
    testWidgets('validates $role with $sex and birth $birth before writing', (
      tester,
    ) async {
      final repository = _Repository();
      final candidate = GenealogyCandidate(
        species: 'CAT',
        id: 'candidate',
        name: 'Luna',
        code: 'AR-F002',
        sameOwner: true,
        sex: sex,
        unknownBirthDate: birth == 'estimated',
        approximateAgeMaxMonths: birth == 'estimated' ? 240 : null,
        birthDate: birth == 'estimated'
            ? DateTime(2021)
            : birth == null
            ? null
            : DateTime.parse(birth),
      );
      when(
        () => repository.suggestAnimals('root', 'AR-F002'),
      ).thenAnswer((_) async => [candidate]);
      when(
        () => repository.findAnimal('root', 'AR-F002'),
      ).thenAnswer((_) async => candidate);
      var writes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRelativeForm(
            animal: const AnimalModel(
              id: 'root',
              name: 'Thor',
              code: 'AR-F001',
              family: 'Felino',
              species: 'CAT',
              sex: 'macho',
              birthdate: '2020-01-01',
            ),
            repository: repository,
            relationship: role,
            enforceParentRole: role.isParent,
            coParent: role == GenealogyRelationship.child
                ? const GenealogyRelative(
                    id: 'partner',
                    name: 'Max',
                    relationship: GenealogyRelationship.partner,
                    sex: 'MALE',
                  )
                : null,
            title: 'Parentesco',
            searchById: true,
            saveRegistered: (_, _) async {
              writes++;
            },
          ),
        ),
      );
      await tester.enterText(find.byType(EditableText), 'F002');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      if (error != null) {
        expect(find.byIcon(Icons.info_outline), findsOneWidget);
        expect(find.text(error, findRichText: true), findsNothing);
      }
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      final add = find.widgetWithText(ElevatedButton, 'Agregar');
      if (error != null) {
        expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
        expect(find.byIcon(Icons.check_circle), findsNothing);
      } else {
        await tester.tap(add);
        await tester.pumpAndSettle();
      }
      expect(writes, error == null ? 1 : 0);
      if (error != null) {
        expect(find.text(error, findRichText: true), findsWidgets);
      }
    });
  }

  testWidgets(
    'a registered parent must be older even at the minimum of its range',
    (tester) async {
      final repository = _Repository();
      final now = DateTime.now();
      final birth = DateTime(now.year - 1, now.month, now.day);
      final civilBirth = birth.toIso8601String().split('T').first;
      const young = GenealogyCandidate(
        id: 'young',
        name: 'Luna',
        code: 'AR-F011',
        sameOwner: false,
        species: 'CAT',
        unknownBirthDate: true,
        approximateAgeMinMonths: 0,
        approximateAgeMaxMonths: 6,
      );
      const possible = GenealogyCandidate(
        id: 'possible',
        name: 'Sol',
        code: 'AR-F012',
        sameOwner: false,
        species: 'CAT',
        unknownBirthDate: true,
        approximateAgeMinMonths: 13,
        approximateAgeMaxMonths: 24,
      );
      const lowerOnly = GenealogyCandidate(
        id: 'lower',
        name: 'Nina',
        code: 'AR-F013',
        sameOwner: false,
        species: 'CAT',
        unknownBirthDate: true,
        approximateAgeMinMonths: 6,
      );
      when(
        () => repository.suggestAnimals('root', 'AR-F'),
      ).thenAnswer((_) async => [young, possible, lowerOnly]);
      when(
        () => repository.findAnimal('root', possible.code),
      ).thenAnswer((_) async => possible);
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRelativeForm(
            animal: AnimalModel(
              id: 'root',
              name: 'Thor',
              code: 'AR-F001',
              family: 'Felino',
              species: 'CAT',
              birthdate: civilBirth,
            ),
            repository: repository,
            relationship: GenealogyRelationship.parent,
            title: 'Progenitor',
            searchById: true,
          ),
        ),
      );
      await tester.enterText(find.byType(EditableText), 'F');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Edad aproximada · 0–6 meses'), findsNothing);
      expect(find.text('Edad aproximada · Desde 6 meses'), findsNothing);
      expect(find.textContaining('Fecha de nacimiento'), findsNothing);
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      expect(
        find.text('El progenitor debe haber nacido antes que la cría.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      await tester.tap(find.text('Sol'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    },
  );

  testWidgets('blocks a second parent and points the tooltip at the info icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const preview = GenealogyCandidate(
      species: 'CAT',
      id: 'candidate',
      name: 'Luna',
      code: 'AR-F002',
      sameOwner: true,
    );
    final repository = _Repository();
    when(
      () => repository.suggestAnimals('root', 'AR-F002'),
    ).thenAnswer((_) async => [preview]);
    when(() => repository.findAnimal('root', 'AR-F002')).thenAnswer(
      (_) async => const GenealogyCandidate(
        species: 'CAT',
        id: 'candidate',
        name: 'Luna',
        code: 'AR-F002',
        sameOwner: true,
        sex: 'FEMALE',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: _animal,
          repository: repository,
          relationship: GenealogyRelationship.parent,
          title: 'Progenitor 2',
          searchById: true,
          coParent: const GenealogyRelative(
            id: 'mother',
            name: 'Nina',
            relationship: GenealogyRelationship.mother,
            sex: 'FEMALE',
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText), 'F002');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Luna'));
    await tester.pumpAndSettle();

    const message =
        'El animal seleccionado debe ser macho para registrarlo como padre.';
    final messageText = find.text(message, findRichText: true);
    expect(messageText, findsOneWidget);
    final info = find.byIcon(Icons.info_outline);
    final blockedTile = tester.widget<ListTile>(
      find.ancestor(of: info, matching: find.byType(ListTile)),
    );
    expect(
      (blockedTile.leading as Opacity).opacity,
      AnimalPicture.dimmedOpacity,
    );
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: info, matching: find.byType(Tooltip)),
    );
    final bubble = find.ancestor(
      of: messageText,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            identical(widget.decoration, tooltip.decoration),
      ),
    );
    final rect = tester.getRect(bubble);
    final arrow = (tooltip.decoration as ShapeDecoration).shape.getOuterPath(
      rect,
    );
    final icon = tester.getRect(info);
    expect(rect.left, greaterThanOrEqualTo(24));
    expect(arrow.getBounds().right, lessThanOrEqualTo(375 - 24));
    expect(arrow.getBounds().right, lessThan(icon.left));
    expect(arrow.contains(Offset(rect.right + 3, icon.center.dy)), isTrue);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Agregar'),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byType(EditableText));
    await tester.pumpAndSettle();
    expect(find.text(message, findRichText: true), findsNothing);
    await tester.tap(find.text('Luna'));
    await tester.pumpAndSettle();
    expect(find.text(message, findRichText: true), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(message, findRichText: true), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(message, findRichText: true), findsNothing);
    verify(() => repository.findAnimal('root', 'AR-F002')).called(1);
  });

  for (final editing in [false, true]) {
    testWidgets(
      'seleccionar un rango para progenitor de cría de 2 años (edición: $editing)',
      (tester) async {
        tester.view.physicalSize = const Size(420, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final now = DateTime.now();
        final birth = DateTime(now.year - 2, now.month, now.day);
        await tester.pumpWidget(
          MaterialApp(
            home: GenealogyRelativeForm(
              animal: AnimalModel(
                id: 'root',
                name: 'Thor',
                code: 'AR-F001',
                family: 'Felino',
                species: 'CAT',
                birthdate: birth.toIso8601String(),
              ),
              repository: _Repository(),
              relationship: GenealogyRelationship.parent,
              title: 'Progenitor',
              searchById: false,
              editing: editing
                  ? GenealogyRelative(
                      id: 'parent',
                      treeAnimalId: 'root',
                      name: 'Luna',
                      isManual: true,
                      relationship: GenealogyRelationship.parent,
                      birthDate: DateTime(now.year - 5),
                    )
                  : null,
            ),
          ),
        );
        await tester.enterText(find.byType(EditableText).first, 'Luna');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        final toggle = find.text('No sé la fecha exacta');
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final save = find.widgetWithText(
          ElevatedButton,
          editing ? 'Guardar cambios' : 'Guardar',
        );
        for (final label in [
          '0-6 meses',
          '1-3 años',
          '7-11 meses',
          '4-6 años',
        ]) {
          final dropdown = find.byType(AppDropdown<(int, int)>);
          final arrow = find.descendant(
            of: dropdown,
            matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
          );
          await tester.ensureVisible(arrow);
          await tester.tap(arrow);
          await tester.pumpAndSettle();
          final option = find.descendant(
            of: dropdown,
            matching: find.text(label),
          );
          await tester.ensureVisible(option);
          await tester.tap(option);
          await tester.pumpAndSettle();
          expect(
            tester.widget<AppDropdown<(int, int)>>(dropdown).value,
            AnimalModel.approximateAgeRanges[label],
          );
          final valid = label == '4-6 años';
          expect(
            tester.widget<AppDropdown<(int, int)>>(dropdown).errorText,
            isNull,
          );
          expect(tester.widget<ElevatedButton>(save).onPressed != null, valid);
          expect(
            find.text('El progenitor debe haber nacido antes que la cría.'),
            valid ? findsNothing : findsOneWidget,
          );
        }
      },
    );
  }
  for (final estimatedChild in [false, true]) {
    testWidgets(
      'progenitor manual debe ser mayor que la cría (edad estimada: $estimatedChild)',
      (tester) async {
        final now = DateTime.now();
        final birth = DateTime(now.year - 7, 1, 1);
        await tester.pumpWidget(
          MaterialApp(
            home: GenealogyRelativeForm(
              animal: AnimalModel(
                id: 'root',
                name: 'Thor',
                code: 'AR-F001',
                family: 'Felino',
                species: 'CAT',
                birthdate: estimatedChild
                    ? null
                    : '${birth.year}-01-01T00:00:00+05:00',
                unknownBirthDate: estimatedChild,
                approximateAgeMinMonths: estimatedChild ? 72 : null,
                approximateAgeMaxMonths: estimatedChild ? 96 : null,
              ),
              repository: _Repository(),
              relationship: GenealogyRelationship.father,
              title: 'Padre',
              searchById: false,
            ),
          ),
        );
        await tester.enterText(find.byType(EditableText).first, 'Pino');
        final save = find.widgetWithText(ElevatedButton, 'Guardar');
        void check(bool valid) {
          expect(tester.widget<ElevatedButton>(save).onPressed != null, valid);
          expect(
            find.text('El progenitor debe haber nacido antes que la cría.'),
            valid ? findsNothing : findsOneWidget,
          );
        }

        final date = tester.widget<CustomDateField>(
          find.byType(CustomDateField).first,
        );
        date.onChanged!(birth);
        await tester.pump();
        check(false);
        date.onChanged!(DateTime(now.year - 9));
        await tester.pump();
        check(true);
        await tester.tap(find.text('No sé la fecha exacta'));
        await tester.pumpAndSettle();
        final ranges = find.byType(AppDropdown<(int, int)>);
        for (final age in [(48, 72), (72, 96), (84, 120), (132, 180)]) {
          tester.widget<AppDropdown<(int, int)>>(ranges).onChanged!(age);
          await tester.pumpAndSettle();
          check(age == (132, 180));
        }
      },
    );
  }

  for (final role in [
    GenealogyRelationship.mother,
    GenealogyRelationship.child,
  ]) {
    testWidgets('valida todos los rangos de edad al agregar $role', (
      tester,
    ) async {
      final ranges = AnimalModel.approximateAgeRanges.values;
      for (final root in ranges) {
        await tester.pumpWidget(
          MaterialApp(
            home: GenealogyRelativeForm(
              key: ValueKey(root),
              animal: AnimalModel(
                id: 'root',
                name: 'Thor',
                code: 'AR-F001',
                family: 'Felino',
                unknownBirthDate: true,
                approximateAgeMinMonths: root.$1,
                approximateAgeMaxMonths: root.$2,
              ),
              repository: _Repository(),
              relationship: role,
              title: 'Parentesco',
              searchById: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).first, 'Luna');
        final toggle = find.text('No sé la fecha exacta');
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        for (final selected in ranges) {
          tester
              .widget<AppDropdown<(int, int)>>(
                find.byType(AppDropdown<(int, int)>),
              )
              .onChanged!(selected);
          await tester.pump();
          final parent = role.isParent ? selected : root;
          final child = role.isParent ? root : selected;
          final valid = parent.$1 > child.$2;
          final save = find.widgetWithText(ElevatedButton, 'Guardar');
          expect(
            tester.widget<ElevatedButton>(save).onPressed != null,
            valid,
            reason: 'Progenitor $parent, cría $child',
          );
          expect(
            find.text('El progenitor debe haber nacido antes que la cría.'),
            valid ? findsNothing : findsOneWidget,
          );
        }
      }
    });
  }

  testWidgets('bloquea por ID el mismo rango de 1 a 3 años que la cría', (
    tester,
  ) async {
    final repository = _Repository();
    const candidate = GenealogyCandidate(
      id: 'father',
      code: 'AR-F002',
      name: 'Pino',
      species: 'CAT',
      sameOwner: true,
      sex: 'MALE',
      unknownBirthDate: true,
      approximateAgeMinMonths: 12,
      approximateAgeMaxMonths: 36,
    );
    when(
      () => repository.suggestAnimals('root', 'AR-F002'),
    ).thenAnswer((_) async => [candidate]);
    when(
      () => repository.findAnimal('root', 'AR-F002'),
    ).thenAnswer((_) async => candidate);
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: const AnimalModel(
            id: 'root',
            name: 'Thor',
            code: 'AR-F001',
            family: 'Felino',
            species: 'CAT',
            unknownBirthDate: true,
            approximateAgeMinMonths: 12,
            approximateAgeMaxMonths: 36,
          ),
          repository: repository,
          relationship: GenealogyRelationship.father,
          title: 'Padre',
          searchById: true,
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText), 'F002');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pino'));
    await tester.pumpAndSettle();
    expect(
      find.text('El progenitor debe haber nacido antes que la cría.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Agregar'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('al editar se respetan las edades de ambas generaciones', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: const AnimalModel(
            id: 'root',
            name: 'Thor',
            code: 'AR-F001',
            family: 'Felino',
          ),
          repository: _Repository(),
          relationship: GenealogyRelationship.child,
          title: 'Luna',
          searchById: false,
          editing: const GenealogyRelative(
            id: 'middle',
            treeAnimalId: 'root',
            name: 'Luna',
            isManual: true,
            relationship: GenealogyRelationship.child,
            approximateAgeMinMonths: 60,
            approximateAgeMaxMonths: 60,
          ),
          parents: const [
            GenealogyRelative(
              id: 'father',
              name: 'Pino',
              relationship: GenealogyRelationship.father,
              approximateAgeMinMonths: 84,
              approximateAgeMaxMonths: 120,
            ),
          ],
          children: const [
            GenealogyRelative(
              id: 'child',
              name: 'Sol',
              relationship: GenealogyRelationship.child,
              approximateAgeMinMonths: 12,
              approximateAgeMaxMonths: 36,
            ),
          ],
        ),
      ),
    );
    for (final age in [(12, 36), (84, 120), (48, 72)]) {
      tester
          .widget<AppDropdown<(int, int)>>(find.byType(AppDropdown<(int, int)>))
          .onChanged!(age);
      await tester.pumpAndSettle();
      final save = find.widgetWithText(ElevatedButton, 'Guardar cambios');
      expect(
        tester.widget<ElevatedButton>(save).onPressed != null,
        age == (48, 72),
      );
    }
  });

  testWidgets('shows birth date errors inline and updates save on selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: const AnimalModel(
            id: 'root',
            name: 'Thor',
            code: 'AR-F001',
            family: 'Felino',
            species: 'CAT',
            birthdate: '2020-01-01',
          ),
          repository: _Repository(),
          relationship: GenealogyRelationship.parent,
          title: 'Progenitor 1',
          searchById: false,
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText).first, 'Luna');
    final date = find.byType(CustomDateField);
    final save = find.widgetWithText(ElevatedButton, 'Guardar');
    final error = find.text(
      'El progenitor debe haber nacido antes que la cría.',
    );

    tester.widget<CustomDateField>(date).onChanged!(DateTime(2021));
    await tester.pump();
    expect(error, findsOneWidget);
    expect(
      tester.getTopLeft(error).dy,
      greaterThan(tester.getBottomLeft(date).dy),
    );
    expect(
      tester.getBottomLeft(error).dy,
      lessThan(tester.getTopLeft(find.text('Sexo')).dy),
    );
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);

    tester.widget<CustomDateField>(date).onChanged!(DateTime(2019));
    await tester.pump();
    expect(error, findsNothing);
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
  });

  testWidgets('selects and locks the opposite sex for a new partner', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: const AnimalModel(
            id: 'root',
            name: 'Thor',
            code: 'AR-F001',
            family: 'Felino',
            species: 'CAT',
            sex: 'MALE',
          ),
          repository: _Repository(),
          relationship: GenealogyRelationship.partner,
          title: 'Pareja',
          searchById: false,
        ),
      ),
    );
    final controls = tester.widgetList<CustomRadioButton<GenealogySex>>(
      find.byType(CustomRadioButton<GenealogySex>),
    );
    expect(controls, hasLength(2));
    for (final radio in controls) {
      expect(radio.groupValue, GenealogySex.female);
      expect(radio.onChanged, isNull);
    }
  });

  for (final role in [
    GenealogyRelationship.parent,
    GenealogyRelationship.child,
    GenealogyRelationship.partner,
    GenealogyRelationship.sibling,
  ]) {
    testWidgets('filters suggestions and exact codes by species for $role', (
      tester,
    ) async {
      final repository = _Repository();
      const same = GenealogyCandidate(
        id: 'cat',
        name: 'Luna',
        code: 'AR-F011',
        sameOwner: false,
        species: 'CAT',
      );
      const different = GenealogyCandidate(
        id: 'dog',
        name: 'Max',
        code: 'AR-C012',
        sameOwner: false,
        species: 'DOG',
      );
      const unknown = GenealogyCandidate(
        id: 'unknown',
        name: 'Sol',
        code: 'AR-X013',
        sameOwner: false,
      );
      when(
        () => repository.suggestAnimals('root', 'AR-F'),
      ).thenAnswer((_) async => [same, different, unknown]);
      when(
        () => repository.findAnimal('root', different.code),
      ).thenAnswer((_) async => different);
      when(
        () => repository.findAnimal('root', unknown.code),
      ).thenAnswer((_) async => unknown);
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRelativeForm(
            animal: _animal,
            primaryAnimalSpecies: 'GATO',
            repository: repository,
            relationship: role,
            title: 'Familia',
            searchById: true,
          ),
        ),
      );
      final search = find.byType(EditableText);
      await tester.enterText(search, 'F');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Max'), findsNothing);
      expect(find.text('Sol'), findsNothing);

      await tester.enterText(search, 'C012');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Max'), findsNothing);
      expect(
        find.text('No se encontraron animales de la misma especie.'),
        findsOneWidget,
      );

      await tester.enterText(search, 'X013');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Sol'), findsNothing);
      expect(
        find.text(
          'No se pudo verificar la especie de los animales encontrados.',
        ),
        findsOneWidget,
      );
    });
  }

  for (final (role, message) in [
    (
      GenealogyRelationship.father,
      'Un animal no puede registrarse como su propio padre.',
    ),
    (
      GenealogyRelationship.mother,
      'Un animal no puede registrarse como su propia madre.',
    ),
    (
      GenealogyRelationship.parent,
      'Un animal no puede ser su propio ancestro. Revisa las relaciones genealógicas registradas.',
    ),
    (
      GenealogyRelationship.child,
      'Un animal no puede ser su propio descendiente. Revisa las relaciones genealógicas registradas.',
    ),
    (
      GenealogyRelationship.partner,
      'Un animal no puede ser su propia pareja.',
    ),
    (
      GenealogyRelationship.sibling,
      'Un animal no puede registrarse como su propio hermano.',
    ),
  ]) {
    testWidgets('shows the disabled root for $role by prefix and exact ID', (
      tester,
    ) async {
      final repository = _Repository();
      when(() => repository.suggestAnimals('root', 'AR-F00')).thenAnswer(
        (_) async => [
          if (role.isParent)
            const GenealogyCandidate(
              id: 'root',
              name: 'Thor',
              code: 'AR-F001',
              species: 'CAT',
              sameOwner: true,
            ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GenealogyRelativeForm(
            animal: _animal,
            repository: repository,
            relationship: role,
            title: 'Familia',
            searchById: true,
          ),
        ),
      );
      final search = find.byType(EditableText);
      await tester.enterText(search, 'F00');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Thor'), findsOneWidget);
      expect(tester.widget<ListTile>(find.byType(ListTile)).enabled, isFalse);
      await tester.enterText(search, 'F001');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Thor'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();
      expect(find.text(message, findRichText: true), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      final add = find.widgetWithText(ElevatedButton, 'Agregar');
      expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
    });
  }

  for (final slot in ['Prog. 1', 'Prog. 2']) {
    testWidgets('root cannot be $slot of its manual parent', (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer(
        (_) async => const [
          GenealogyRelative(
            id: 'manual-link',
            memberId: 'manual-member',
            treeAnimalId: 'root',
            name: 'Madera',
            relationship: GenealogyRelationship.father,
            isManual: true,
            sex: 'MALE',
          ),
        ],
      );
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Madera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progenitores'));
      await tester.pumpAndSettle();
      final slots = find.text(slot);
      final upperSlot = List.generate(slots.evaluate().length, slots.at).reduce(
        (a, b) => tester.getCenter(a).dy < tester.getCenter(b).dy ? a : b,
      );
      await tester.tap(upperSlot);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      final form = tester.widget<GenealogyRelativeForm>(
        find.byType(GenealogyRelativeForm),
      );
      expect(form.relationshipAnchor?.id, 'manual-link');
      await tester.enterText(find.byType(EditableText), 'F001');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thor'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Un animal no puede ser su propio ancestro. Revisa las relaciones genealógicas registradas.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      final add = find.widgetWithText(ElevatedButton, 'Agregar');
      expect(tester.widget<ElevatedButton>(add).onPressed, isNull);
    });
  }

  testWidgets('lists selectable animals first even after details load', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository();
    GenealogyCandidate animal(int id, String? sex) => GenealogyCandidate(
      species: 'CAT',
      id: 'candidate-$id',
      name: 'Animal $id',
      code: 'AR-F00$id',
      sameOwner: false,
      sex: sex,
    );
    when(() => repository.suggestAnimals('root', 'AR-F')).thenAnswer(
      (_) async => [
        animal(2, 'MALE'),
        animal(3, null),
        animal(4, 'MALE'),
        animal(5, 'FEMALE'),
      ],
    );
    when(
      () => repository.findAnimal('root', 'AR-F003'),
    ).thenAnswer((_) async => animal(3, 'MALE'));
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: _animal,
          repository: repository,
          relationship: GenealogyRelationship.parent,
          title: 'Progenitor 2',
          searchById: true,
          coParent: const GenealogyRelative(
            id: 'father',
            name: 'Max',
            relationship: GenealogyRelationship.father,
            sex: 'MALE',
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText), 'F');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    double top(int id) => tester.getTopLeft(find.text('Animal $id')).dy;
    expect(top(3), lessThan(top(5)));
    expect(top(5), lessThan(top(2)));
    expect(top(2), lessThan(top(4)));
    expect(find.byIcon(Icons.info_outline), findsNWidgets(3));

    await tester.tap(find.text('Animal 3'));
    await tester.pumpAndSettle();
    expect(top(5), lessThan(top(2)));
    expect(top(2), lessThan(top(3)));
    expect(top(3), lessThan(top(4)));
    expect(top(4), lessThan(tester.getTopLeft(find.text('Thor')).dy));
    expect(find.byIcon(Icons.info_outline), findsNWidgets(4));
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });

  testWidgets('shows every ID match in one lazy scrolling list', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.suggestAnimals('root', 'AR-F')).thenAnswer(
      (_) async => List.generate(
        23,
        (index) => GenealogyCandidate(
          species: 'CAT',
          id: 'candidate-$index',
          name: 'Candidato $index',
          code: 'AR-F${100 + index}',
          sameOwner: false,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: GenealogyRelativeForm(
          animal: _animal,
          repository: repository,
          relationship: GenealogyRelationship.child,
          title: 'Cría',
          searchById: true,
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText), 'F');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Candidato 0'), findsOneWidget);
    expect(find.text('Candidato 22'), findsNothing);
    final list = find.byType(ListView);
    expect(list, findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Candidato 22'),
      300,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Candidato 22'), findsOneWidget);
    verify(() => repository.suggestAnimals('root', 'AR-F')).called(1);
  });

  testWidgets(
    'finds matches from the first letter and shows the pending parent link',
    (tester) async {
      final repository = _Repository();
      final relatives = <GenealogyRelative>[];
      const candidate = GenealogyCandidate(
        species: 'CAT',
        id: 'relative',
        name: 'Berlín',
        code: 'AR-F012',
        sameOwner: false,
        profilePictureUrl: 'https://photos.example.invalid/berlin-preview',
        ownerName: 'Lorena',
        ownerEmail: 'lorena@example.com',
      );
      const longTutorName = 'María Alejandra de los Ángeles Rodríguez Vélez';
      when(
        () => repository.tree('root'),
      ).thenAnswer((_) async => List.of(relatives));
      when(() => repository.suggestAnimals('root', 'AR-F')).thenAnswer(
        (_) async => [
          candidate,
          const GenealogyCandidate(
            species: 'CAT',
            id: 'other',
            name: 'Luna',
            code: 'AR-F013',
            sameOwner: false,
            ownerName: longTutorName,
            ownerEmail: 'alejandra@example.com',
          ),
        ],
      );
      when(
        () => repository.requestFirstParent('root', candidate.id, any()),
      ).thenAnswer(
        (_) async => relatives.add(
          const GenealogyRelative(
            id: 'request',
            name: 'Berlín',
            relationship: GenealogyRelationship.parent,
            familyBranchId: 'family',
            pending: true,
          ),
        ),
      );

      when(() => repository.request('request')).thenAnswer(
        (_) async => const GenealogyRequest(
          id: 'request',
          sourceName: 'Thor',
          targetName: 'Berlín',
          targetAnimalId: 'relative',
          relationship: GenealogyRelationship.parent,
          status: 'PENDING',
          incoming: false,
          initiatedByChild: true,
          familyBranchId: 'family',
        ),
      );
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Progenitores'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prog. 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      final title = find.text('Progenitor 2');
      final subtitle = find.text(
        'Ingresa el ID de AnimalRecord del animal que deseas agregar',
      );
      final searchField = find.byType(AnimalRecordSearchField);
      expect(tester.widget<Text>(title).style, AppTypography.body1);
      expect(
        tester
            .widget<GenealogyPageLayout>(find.byType(GenealogyPageLayout))
            .showHeaderShadow,
        isFalse,
      );
      expect(
        tester.getTopLeft(subtitle).dy - tester.getBottomLeft(title).dy,
        24,
      );
      expect(
        tester.getTopLeft(searchField).dy - tester.getBottomLeft(subtitle).dy,
        24,
      );
      expect(
        tester.widget<Text>(find.text('AR -')).style,
        AppTypography.body4.copyWith(color: AppColors.greyMedio),
      );
      await tester.enterText(find.byType(EditableText), '0');
      await tester.pump(const Duration(milliseconds: 300));
      verifyNever(() => repository.suggestAnimals('root', any()));
      verifyNever(() => repository.findAnimal('root', any()));
      when(
        () => repository.suggestAnimals('root', 'AR-FE'),
      ).thenAnswer((_) async => []);
      await tester.enterText(find.byType(EditableText), 'AR-fe');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      verify(() => repository.suggestAnimals('root', 'AR-FE')).called(1);
      await tester.enterText(find.byType(EditableText), 'f');
      await tester.pump(const Duration(milliseconds: 299));
      verifyNever(() => repository.suggestAnimals('root', any()));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      verify(() => repository.suggestAnimals('root', 'AR-F')).called(1);
      expect(find.text('Berlín'), findsOneWidget);
      expect(find.text('Luna'), findsOneWidget);
      final prefix = tester.getRect(find.text('AR -'));
      final input = tester.getRect(find.byType(EditableText));
      final searchCenter = tester.getCenter(searchField).dy;
      expect(input.left - prefix.right, 4);
      expect(prefix.center.dy, closeTo(searchCenter, 1));
      expect(input.center.dy, closeTo(searchCenter, 1));
      expect(
        tester.getCenter(configuredTooltip('Limpiar búsqueda')).dy,
        closeTo(searchCenter, 1),
      );
      final resultImage = find.descendant(
        of: find.widgetWithText(ListTile, 'Berlín'),
        matching: find.byType(AnimalPicture),
      );
      final card = find.widgetWithText(ListTile, 'Berlín');
      final longCard = tester.getRect(find.widgetWithText(ListTile, 'Luna'));
      final tutor = tester.getRect(find.text(longTutorName));
      final maskedEmail = tester.getRect(find.text('alej***@exam***'));
      expect(
        tutor.height,
        greaterThan(tester.getSize(find.text('Luna')).height),
      );
      expect(longCard.height, greaterThan(tester.getSize(card).height));
      expect(tutor.right, lessThan(longCard.right));
      expect(maskedEmail.bottom, lessThan(longCard.bottom));
      final owner = find.descendant(of: card, matching: find.text('Lorena'));
      final code = find.descendant(of: card, matching: find.text('AR-F012'));
      final email = find.descendant(
        of: card,
        matching: find.text('lore***@exam***'),
      );
      expect(find.text('Animales encontrados'), findsNothing);
      expect(tester.widget<Text>(code).style, AppTypography.body4);
      for (final tutorField in [owner, email]) {
        expect(
          tester.widget<Text>(tutorField).style,
          AppTypography.body4.copyWith(color: AppColors.greyBordes),
        );
      }
      expect(
        tester.getTopLeft(card).dy - tester.getBottomLeft(searchField).dy,
        24,
      );
      expect(
        tester.getTopLeft(resultImage).dx,
        tester.getTopLeft(searchField).dx,
      );
      expect(
        tester.getCenter(owner).dy,
        closeTo(tester.getCenter(find.text('Berlín')).dy, 1),
      );
      expect(
        tester.getCenter(code).dy,
        greaterThan(tester.getCenter(owner).dy),
      );
      expect(
        tester.getCenter(email).dy,
        greaterThan(tester.getCenter(code).dy),
      );
      expect(find.text('lorena@example.com'), findsNothing);
      expect(
        tester.widget<AnimalPicture>(resultImage).animal.imageUrl,
        candidate.profilePictureUrl,
      );
      expect(
        tester
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Enviar solicitud'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Berlín'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(
        tester.element(card).findAncestorWidgetOfExactType<Material>()?.type,
        MaterialType.transparency,
      );
      await tester.tap(find.text('Enviar solicitud'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find
              .ancestor(of: find.text('Berlín'), matching: find.byType(Column))
              .first,
          matching: find.text('Confirmación pendiente'),
        ),
        findsOneWidget,
      );
      await tester.tap(configuredTooltip('Confirmación pendiente'));
      await tester.pumpAndSettle();
      final sheetText = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Text),
      );
      expect(tester.widgetList<Text>(sheetText).map((text) => text.data), [
        'Berlín',
        'Cancelar solicitud',
        'Cerrar',
      ]);
      verify(
        () => repository.requestFirstParent('root', candidate.id, any()),
      ).called(1);
    },
  );

  testWidgets(
    'starts a registered child in a family and requests its second parent there',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository);
      const pelos = GenealogyCandidate(
        species: 'CAT',
        id: 'pelos',
        name: 'Pelos',
        code: 'AR-F060',
        sameOwner: false,
      );
      const silvestre = GenealogyCandidate(
        species: 'CAT',
        id: 'silvestre',
        name: 'Silvestre',
        code: 'AR-S055',
        sameOwner: false,
      );
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      when(
        () => repository.suggestAnimals('root', 'AR-F'),
      ).thenAnswer((_) async => [pelos]);
      when(
        () => repository.suggestAnimals('root', 'AR-S'),
      ).thenAnswer((_) async => [silvestre]);
      when(
        () => repository.requestFamilyChild(
          'root',
          any(),
          any(),
          branchId: 'persistent-branch',
        ),
      ).thenAnswer((call) async {
        final member = call.positionalArguments[1] as GenealogyMemberInput;
        expect(member.animalId, 'pelos');
        family.children.add(
          const GenealogyRelative(
            id: 'pelos',
            relativeAnimalId: 'pelos',
            name: 'Pelos',
            relationship: GenealogyRelationship.child,
            parentIds: ['root'],
          ),
        );
      });
      when(
        () => repository.requestBranchPartner(
          'root',
          'persistent-branch',
          'silvestre',
          any(),
          childAnimalId: 'pelos',
        ),
      ).thenAnswer((_) async {});

      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cría'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cría 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'F');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pelos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();

      expect(find.text('Pelos'), findsOneWidget);
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'S');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Silvestre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar solicitud'));
      await tester.pumpAndSettle();

      verify(() => repository.createBranch('root', any())).called(1);
      verifyNever(() => repository.requestFamilyChild('root', any(), any()));
      verify(
        () => repository.requestBranchPartner(
          'root',
          'persistent-branch',
          'silvestre',
          any(),
          childAnimalId: 'pelos',
        ),
      ).called(1);
      expect(find.text('Pelos'), findsOneWidget);
      expect(find.text('Pareja 2'), findsNothing);
    },
  );

  for (final shared in [false, true]) {
    testWidgets(
      'fills Prog. 2 directly by ID and keeps the first parent confirmed (shared: $shared)',
      (tester) async {
        final repository = _Repository();
        const silvestre = GenealogyRelative(
          id: 'silvestre',
          relativeAnimalId: 'silvestre',
          name: 'Silvestre',
          relationship: GenealogyRelationship.parent,
        );
        const proposed = GenealogyRelative(
          id: 'second-request',
          relativeAnimalId: 'athena',
          name: 'Athena',
          relationship: GenealogyRelationship.partner,
          familyBranchId: 'family',
          pending: true,
        );
        const candidate = GenealogyCandidate(
          species: 'CAT',
          id: 'athena',
          name: 'Athena',
          code: 'AR-A123',
          sameOwner: false,
        );
        var pending = false;
        var confirmed = false;
        for (final viewer in ['root', 'silvestre', 'sibling', 'athena']) {
          when(() => repository.tree(viewer)).thenAnswer((_) async => []);
          when(() => repository.familyBranches(viewer)).thenAnswer(
            (_) async => [
              PersistentGenealogyBranch(
                id: 'family',
                revision: '1',
                root: silvestre,
                pendingPartner: pending && !confirmed ? proposed : null,
                partner: confirmed
                    ? const GenealogyRelative(
                        id: 'athena',
                        relativeAnimalId: 'athena',
                        name: 'Athena',
                        relationship: GenealogyRelationship.partner,
                      )
                    : null,
                children: [
                  GenealogyRelative(
                    id: 'root',
                    relativeAnimalId: 'root',
                    name: 'Thor',
                    relationship: GenealogyRelationship.child,
                    parentIds: ['silvestre', if (confirmed) 'athena'],
                  ),
                  if (shared)
                    const GenealogyRelative(
                      id: 'sibling',
                      relativeAnimalId: 'sibling',
                      name: 'Hermano',
                      relationship: GenealogyRelationship.child,
                      parentIds: ['silvestre'],
                    ),
                ],
              ),
            ],
          );
        }
        when(
          () => repository.suggestAnimals('root', 'AR-A'),
        ).thenAnswer((_) async => [candidate]);
        when(
          () => repository.requestBranchPartner(
            'root',
            'family',
            'athena',
            any(),
            childAnimalId: 'root',
          ),
        ).thenAnswer((_) async => pending = true);

        await openTree(tester, repository);
        List<Offset> positions(String secondParent) {
          final origin = tester.getCenter(animalNode('Silvestre'));
          return [
            for (final name in [secondParent, 'Thor', 'Hermano'])
              tester.getCenter(animalNode(name)) - origin,
          ];
        }

        final before = shared ? positions('Progenitor 2') : null;
        expect(find.text('Silvestre'), findsOneWidget);
        await tester.tap(find.text('Prog. 2'));
        await tester.pumpAndSettle();
        expect(find.text('Eliminar'), findsNothing);
        expect(
          find.widgetWithText(ListTile, 'Agregar detalles'),
          findsOneWidget,
        );
        await tester.tap(find.text('Buscar ID'));
        await tester.pumpAndSettle();
        expect(find.byType(GenealogyRelativeForm), findsOneWidget);
        expect(find.text('Buscar ID del padre'), findsNothing);
        expect(find.text('Buscar ID de la madre'), findsNothing);
        await tester.enterText(find.byType(EditableText), 'A');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Athena'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enviar solicitud'));
        await tester.pumpAndSettle();

        expect(find.text('Silvestre'), findsOneWidget);
        expect(
          find.descendant(
            of: find
                .ancestor(
                  of: find.text('Athena'),
                  matching: find.byType(Column),
                )
                .first,
            matching: find.text('Confirmación pendiente'),
          ),
          findsOneWidget,
        );
        expect(find.text('Prog. 2'), findsNothing);
        verify(
          () => repository.requestBranchPartner(
            'root',
            'family',
            'athena',
            any(),
            childAnimalId: 'root',
          ),
        ).called(1);
        if (shared) {
          expect(positions('Athena'), before);
          when(() => repository.request('second-request')).thenAnswer(
            (_) async => const GenealogyRequest(
              id: 'second-request',
              sourceName: 'Silvestre',
              targetName: 'Athena',
              targetAnimalId: 'athena',
              relationship: GenealogyRelationship.partner,
              status: 'PENDING',
              incoming: false,
              initiatorAnimalId: 'root',
              approvals: (
                requiredCount: 2,
                accepted: 1,
                canDecide: false,
                viewerDecision: null,
              ),
              familyPartner: (
                children: [
                  GenealogyRelative(
                    id: 'root',
                    name: 'Thor',
                    relationship: GenealogyRelationship.child,
                  ),
                ],
                inviteChildrenSeparately: false,
                childRequestIds: [],
              ),
            ),
          );
          await tester.tap(configuredTooltip('Confirmación pendiente'));
          await tester.pumpAndSettle();
          final sheetText = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Text),
          );
          expect(tester.widgetList<Text>(sheetText).map((text) => text.data), [
            'Athena',
            'Cancelar solicitud',
            'Cerrar',
          ]);
          await tester.tap(find.text('Cerrar'));
          await tester.pumpAndSettle();
          ({List<(Offset, Offset)> lines, List<(Offset, Offset)> pending})
          edges() {
            final painter =
                tester
                        .widget<CustomPaint>(
                          find.byWidgetPredicate(
                            (widget) =>
                                widget is CustomPaint &&
                                widget.painter?.runtimeType.toString() ==
                                    '_GenealogyLines',
                          ),
                        )
                        .painter
                    as dynamic;
            return (
              lines: painter.lines as List<(Offset, Offset)>,
              pending: painter.pendingLines as List<(Offset, Offset)>,
            );
          }

          final proposedEdges = edges();
          expect(proposedEdges.pending, hasLength(1));
          expect(proposedEdges.lines.first.$2, proposedEdges.pending.single.$1);
          for (final accepted in [false, true]) {
            confirmed = accepted;
            List<(Offset, Offset)>? confirmedLines;
            for (final (id, name) in [
              ('silvestre', 'Silvestre'),
              ('sibling', 'Hermano'),
              ('root', 'Thor'),
              if (accepted) ('athena', 'Athena'),
            ]) {
              await tester.pumpWidget(const SizedBox.shrink());
              await openTree(
                tester,
                repository,
                animal: AnimalModel(
                  id: id,
                  name: name,
                  code: 'AR-F010',
                  family: 'Felino',
                  species: 'CAT',
                ),
              );
              expect(positions('Athena'), before);
              final drawing = edges();
              if (accepted) {
                expect(drawing.pending, isEmpty);
                confirmedLines ??= drawing.lines;
                expect(drawing.lines, confirmedLines);
                final (father, mother) = drawing.lines.first;
                expect(drawing.lines[1].$1, (father + mother) / 2);
                expect(drawing.lines[4].$1, father);
              } else {
                expect(drawing.lines, proposedEdges.lines);
                expect(drawing.pending, proposedEdges.pending);
              }
            }
          }
        }
      },
    );
  }

  testWidgets(
    'restores the save action when the keyboard closes and displays the root anchor',
    (tester) async {
      final relatives = <Map<String, dynamic>>[];
      final edits = <Map<String, dynamic>>[];
      var detailReads = 0;
      var branchCreated = false;
      Map<String, Object?> family() => {
        'id': 'family',
        'revision': 1,
        'root': {'id': 'root', 'type': 'REGISTERED', 'name': 'Thor'},
        'partner': relatives.firstOrNull,
        'children': [],
      };
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              Object data = {'items': <Map<String, dynamic>>[]};
              var status = 200;
              if (request.path.endsWith('/family-branches')) {
                if (request.method == 'POST') {
                  expect(request.data, isEmpty);
                  expect(request.headers['Idempotency-Key'], isNotEmpty);
                  branchCreated = true;
                  data = family();
                  status = 201;
                } else {
                  data = {
                    'items': [if (branchCreated) family()],
                  };
                }
              } else if (request.path.endsWith(
                '/family-branches/family/partner',
              )) {
                expect(request.method, 'POST');
                expect(request.headers['Idempotency-Key'], isNotEmpty);
                expect(request.data['type'], 'MANUAL');
                final body = request.data['details'] as Map<String, dynamic>;
                expect(body.containsKey('anchorId'), isFalse);
                expect(body.containsKey('relationship'), isFalse);
                final relative = {
                  ...body,
                  'id': 'relative',
                  'anchorId': 'root',
                  'type': 'MANUAL',
                  'relationship': 'PARTNER',
                };
                relatives.add(relative);
                data = family();
                status = 201;
              } else if (request.path == '/animals/root/genealogy') {
                data = {'animalId': 'root', 'items': relatives.toList()};
              } else if (request.path ==
                  '/animals/root/genealogy/manual-relatives/relative') {
                if (request.method == 'PATCH') {
                  edits.add(Map<String, dynamic>.from(request.data as Map));
                  relatives.single.addAll(edits.last);
                } else {
                  expect(request.queryParameters['familyBranchId'], 'family');
                  detailReads++;
                }
                data = {
                  ...relatives.single,
                  'treeAnimalId': 'root',
                  'readOnly': false,
                };
              }
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: data,
                  statusCode: status,
                ),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Buscar ID'))
            .enabled,
        isTrue,
      );
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja 1'), findsOneWidget);
      expect(find.text('Atrás'), findsOneWidget);
      expect(configuredTooltip('Cerrar'), findsNothing);
      final photoPreview = find.byType(AnimalPhotoEditPreview);
      final photo = tester.widget<AnimalPicture>(
        find.descendant(of: photoPreview, matching: find.byType(AnimalPicture)),
      );
      expect(tester.getSize(photoPreview), const Size.square(96));
      expect(photo.animal.species, 'CAT');
      expect(photo.animal.imageUrl, isNull);
      expect(find.text('Ingresa el nombre'), findsOneWidget);
      expect(
        tester.widget<CustomDateField>(find.byType(CustomDateField)).showAge,
        isTrue,
      );
      expect(find.text('Está vivo/a'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'Madera');
      await tester.pump();
      final saveButton = find.widgetWithText(ElevatedButton, 'Guardar');
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNull);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final save = find.text('Guardar');
      expect(save, findsNothing);
      expect(find.text('month dd, yyyy'), findsOneWidget);
      final birthCalendarIcon = find.descendant(
        of: find.byType(CustomDateField),
        matching: find.byType(SvgPicture),
      );
      expect(
        (tester.widget<SvgPicture>(birthCalendarIcon).bytesLoader
                as SvgAssetLoader)
            .assetName,
        'assets/icons/calendar.svg',
      );
      await tester.ensureVisible(birthCalendarIcon);
      await tester.tap(birthCalendarIcon);
      await tester.pump();
      expect(find.byType(CalendarDatePicker), findsNothing);
      tester.view.viewInsets = const FakeViewPadding(bottom: 80);
      await tester.pump();
      expect(find.byType(CalendarDatePicker), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDatePicker), findsOneWidget);
      expect(find.text('Seleccionar fecha'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNotNull);
      Color? birthTextColor() => tester
          .widget<Text>(
            find.descendant(
              of: find.byType(CustomDateField).first,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Text && widget.data?.contains(' (') == true,
              ),
            ),
          )
          .style
          ?.color;
      Color? nameTextColor() => tester
          .widget<EditableText>(find.byType(EditableText).first)
          .style
          .color;
      expect(birthTextColor(), nameTextColor());
      final alive = find.text('Está vivo/a');
      await tester.ensureVisible(alive);
      await tester.tap(alive);
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNotNull);
      final birth = tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .value!;
      final death = tester.widget<CustomDateField>(
        find.byType(CustomDateField).last,
      );
      expect(death.label, 'Fecha de fallecimiento');
      final deathCalendarIcon = find.descendant(
        of: find.byType(CustomDateField).last,
        matching: find.byType(SvgPicture),
      );
      await tester.ensureVisible(deathCalendarIcon);
      await tester.tap(deathCalendarIcon);
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDatePicker), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      death.onChanged!(birth.subtract(const Duration(days: 1)));
      await tester.pump();
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNull);
      death.onChanged!(birth);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNotNull);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(relatives.single['name'], 'Madera');
      expect(relatives.single['isAlive'], false);
      expect(relatives.single['deathDate'], relatives.single['birthDate']);
      expect(find.textContaining('Madera'), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Madera',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eliminar'), findsOneWidget);
      await tester.tap(find.text('Ver detalles'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText).first).readOnly,
        isFalse,
      );
      expect(birthTextColor(), nameTextColor());
      expect(
        find.widgetWithText(ElevatedButton, 'Guardar cambios'),
        findsOneWidget,
      );
      expect(relatives.single['name'], 'Madera');
      expect(relatives.single['relationship'], 'PARTNER');
      final updatedBirth = birth.subtract(const Duration(days: 1));
      await tester.enterText(find.byType(EditableText).first, 'Madera mayor');
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(updatedBirth);
      await tester.pump();
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(edits, [
        {
          'name': 'Madera mayor',
          'birthDate': updatedBirth.toIso8601String().split('T').first,
        },
      ]);
      expect(detailReads, 2);
      expect(relatives.single['id'], 'relative');
      final date = MaterialLocalizations.of(
        tester.element(find.bySemanticsLabel('Madera mayor').first),
      ).formatShortDate(updatedBirth);
      expect(find.textContaining(date), findsNothing);
    },
  );

  testWidgets(
    'rehydrates an existing own link with its profile photo and details',
    (tester) async {
      const photo = 'https://photos.example.invalid/animal-signed';
      final animalLookup = _GetAnimalById();
      when(() => animalLookup('owned-animal')).thenAnswer(
        (_) async => const Right(
          AnimalEntity(
            id: 'owned-animal',
            name: 'Luna',
            code: 'AR-F017',
            species: 'Felino',
            breed: 'Mestiza',
            sex: 'Hembra',
            reproductiveStatus: '',
            birthdate: '2020-08-04',
            hasChip: false,
            isAssociationMember: false,
            temperament: [],
            diagnosis: [],
            ownerId: 'self',
            ownerName: 'Lorena Villa',
            profilePictureUrl: photo,
          ),
        ),
      );
      di.sl.registerSingleton<GetAnimalByIdUseCase>(animalLookup);
      addTearDown(() => di.sl.unregister<GetAnimalByIdUseCase>());

      final requests = <String>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              requests.add(request.path);
              final data = switch (request.path) {
                '/animals/root/genealogy/registered-links' => {
                  'items': [
                    {
                      'id': 'link',
                      'relativeAnimalId': 'owned-animal',
                      'relationship': 'PARTNER',
                      'animal': {'name': 'Luna', 'code': 'AR-F017'},
                    },
                  ],
                },
                '/animals/root/genealogy/registered-animals' => {
                  'id': 'owned-animal',
                  'name': 'Luna',
                  'code': 'AR-F017',
                  'sameOwner': true,
                },
                _ => <String, dynamic>{'items': []},
              };
              handler.resolve(
                Response(requestOptions: request, data: data, statusCode: 200),
              );
            },
          ),
        );
      final repository = AnimalGenealogyRepositoryImpl(
        ApiClient(
          dio: dio,
          logger: Logger(level: Level.off),
        ),
        _Media(),
      );
      await openTree(tester, repository);

      final picture = find.byWidgetPredicate(
        (widget) =>
            widget is AnimalPicture && widget.animal.id == 'owned-animal',
      );
      expect(tester.widget<AnimalPicture>(picture).animal.imageUrl, photo);
      expect(find.textContaining('Aug 4, 2020'), findsNothing);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == 'Luna',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Abrir genealogía'), findsNothing);
      await tester.tap(find.text('Ver detalles'));
      await tester.pumpAndSettle();
      expect(find.text('Lorena Villa'), findsOneWidget);
      expect(find.text('Hembra'), findsOneWidget);
      expect(find.text('Fecha de nacimiento'), findsOneWidget);
      expect(find.textContaining('Agosto 4, 2020 ('), findsOneWidget);
      expect(find.text('Está vivo'), findsOneWidget);
      expect(find.text('Fecha de fallecimiento'), findsNothing);
      expect(configuredTooltip('Cerrar'), findsNothing);
      expect(tester.widget<AnimalPicture>(picture).animal.imageUrl, photo);
      expect(
        requests,
        isNot(contains('/animals/root/genealogy/registered-links/link')),
      );
      verify(() => animalLookup('owned-animal')).called(1);
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(find.text('Genealogía'), findsOneWidget);
    },
  );

  testWidgets(
    'keeps the original animal under the parents and opens the appropriate detail screens',
    (tester) async {
      final repository = _Repository();
      when(() => repository.manualDetails('root', 'father')).thenAnswer(
        (_) async => (
          relative: GenealogyRelative(
            id: 'father',
            name: 'Madera',
            relationship: GenealogyRelationship.father,
            isManual: true,
            birthDate: DateTime(2017, 10, 10),
            treeAnimalId: 'root',
          ),
          photoValidity: null,
        ),
      );
      when(() => repository.tree('root')).thenAnswer(
        (_) async => [
          GenealogyRelative(
            id: 'father',
            name: 'Madera',
            relationship: GenealogyRelationship.father,
            isManual: true,
            birthDate: DateTime(2017, 10, 10),
          ),
          GenealogyRelative(
            id: 'mother',
            name: 'Berlín',
            code: 'AR-F012',
            relationship: GenealogyRelationship.mother,
            sex: 'MALE',
          ),
          const GenealogyRelative(
            id: 'partner',
            name: 'Luna',
            relationship: GenealogyRelationship.partner,
          ),
          const GenealogyRelative(
            id: 'child',
            name: 'Sol',
            relationship: GenealogyRelationship.child,
            familyPartner: GenealogyFamilyPartner(id: 'partner', name: 'Luna'),
          ),
        ],
      );
      when(() => repository.findAnimal('root', 'AR-F012')).thenAnswer(
        (_) async => GenealogyCandidate(
          species: 'CAT',
          id: 'berlin',
          name: 'Berlín',
          code: 'AR-F012',
          sameOwner: false,
          ownerName: 'Lorena Villa',
          birthDate: DateTime(2017, 10, 10),
          deathDate: DateTime(2024, 7, 9),
          isAlive: false,
        ),
      );
      await openTree(tester, repository);
      expect(find.bySemanticsLabel('Cerrar'), findsOneWidget);
      final mainTitleTop = tester.getTopLeft(find.text('Genealogía')).dy;

      Finder circle(String name) => find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      );
      final root = tester.getCenter(circle('Thor'));
      final father = tester.getCenter(circle('Madera'));
      final mother = tester.getCenter(circle('Berlín'));
      final partner = tester.getCenter(circle('Luna'));
      final child = tester.getCenter(circle('Sol'));
      final date = MaterialLocalizations.of(
        tester.element(circle('Thor')),
      ).formatShortDate(DateTime(2017, 10, 10));
      expect(find.textContaining(date), findsNothing);
      expect(find.textContaining('Progenitor\n'), findsNWidgets(2));
      expect(father.dy, mother.dy);
      expect(father.dy, lessThan(root.dy));
      expect((father.dx + mother.dx) / 2, root.dx);
      expect(partner.dy, root.dy);
      expect(partner.dx, greaterThan(root.dx));
      expect(child.dy, greaterThan(root.dy));
      expect(child.dx, (root.dx + partner.dx) / 2);
      expect(find.textContaining('Oct 10, 2017'), findsNothing);

      await tester.tap(circle('Madera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver detalles'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar cambios'), findsOneWidget);
      final manualTitle = find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Madera',
      );
      expect(tester.getTopLeft(manualTitle).dy, mainTitleTop);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Madera',
      );
      expect(configuredTooltip('Cerrar'), findsNothing);
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      await tester.tap(configuredTooltip('Agregar parentesco de Madera'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja'), findsOneWidget);
      expect(find.text('Cría'), findsNothing);
      await tester.tap(find.text('Progenitores'));
      await tester.pumpAndSettle();
      expect(find.text('Prog. 1'), findsOneWidget);
      await tester.tap(find.text('Prog. 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Prog. 1'), findsNothing);
      expect(find.text('Prog. 2'), findsNothing);
      expect(find.byType(AnimalPicture), findsOneWidget);

      await tester.tap(circle('Berlín'));
      await tester.pumpAndSettle();
      expect(find.text('Thor – Progenitor 2'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
      expect(find.text('Abrir genealogía'), findsNothing);
      expect(find.text('Agregar progenitores'), findsNothing);
      await tester.tap(find.text('Ver detalles'));
      await tester.pumpAndSettle();
      expect(configuredTooltip('Cerrar'), findsNothing);
      expect(tester.getTopLeft(find.text('Berlín')).dy, mainTitleTop);
      expect(find.text('AR-F012'), findsOneWidget);
      expect(find.text('Lorena Villa'), findsOneWidget);
      expect(find.text('Octubre 10, 2017'), findsOneWidget);
      expect(find.text('Fecha de fallecimiento'), findsOneWidget);
      expect(find.text('Julio 9, 2024 (6 años)'), findsOneWidget);
      expect(find.text('Macho'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Fecha de fallecimiento')).dy,
        greaterThan(tester.getBottomLeft(find.text('Octubre 10, 2017')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Sexo')).dy,
        greaterThan(
          tester.getBottomLeft(find.text('Julio 9, 2024 (6 años)')).dy,
        ),
      );
      expect(
        tester.getTopLeft(find.text('ID AnimalRecord')).dy,
        greaterThan(tester.getBottomLeft(find.text('Macho')).dy),
      );
      expect(find.text('Está vivo'), findsNothing);
      expect(find.text('Ir a la historia clínica'), findsNothing);
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(find.text('Genealogía'), findsOneWidget);
    },
  );

  testWidgets(
    'adding a child associates the existing individual link on save',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository);
      const child = GenealogyRelative(
        id: 'child-link',
        relativeAnimalId: 'mango',
        name: 'Mango',
        relationship: GenealogyRelationship.child,
        parentIds: ['root'],
      );
      when(
        () => repository.requestFamilyChild(
          'root',
          any(),
          any(),
          associateConfirmed: true,
        ),
      ).thenAnswer((_) async {
        family.id = 'persistent-branch';
        family.children.add(child);
      });
      when(() => repository.tree('root')).thenAnswer((_) async => [child]);
      await openTree(tester, repository);
      expect(find.text('Pareja 1'), findsOneWidget);
      await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.title as Text).data),
        ['Agregar detalles', 'Buscar ID'],
      );
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(family.id, isNull);
      await tester.enterText(find.byType(EditableText).first, 'Nube');
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final input =
          verify(
                () => repository.requestFamilyChild(
                  'root',
                  captureAny(),
                  any(),
                  associateConfirmed: true,
                ),
              ).captured.single
              as GenealogyMemberInput;
      expect(input.animalId, 'mango');
      expect(family.children.map((child) => child.name), ['Mango', 'Nube']);
      expect(find.byType(GenealogyRelativeForm), findsNothing);
    },
  );

  testWidgets(
    'removing the last child hides an empty blue partner branch after reopening',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository)..id = 'persistent-branch';
      family.children.add(
        const GenealogyRelative(
          id: 'mango',
          name: 'Mango',
          isManual: true,
          relationship: GenealogyRelationship.child,
        ),
      );
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      when(
        () => repository.removeBranchMember(
          'root',
          'persistent-branch',
          'mango',
          GenealogyRelationship.child,
          any(),
        ),
      ).thenAnswer((_) async => family.children.clear());
      await openTree(tester, repository);
      expect(find.text('Pareja 1'), findsOneWidget);
      await tester.tap(animalNode('Mango'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(2));
      expect(find.text('Ver detalles'), findsOneWidget);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja 1'), findsNothing);
      expect(configuredTooltip('Agregar cría de Pareja 1'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository);
      expect(find.text('Pareja 1'), findsNothing);
    },
  );

  testWidgets(
    'keeps the blue partner slot with the saved child and fills the same branch',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository);
      final relatives = family.children;
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cría'));
      await tester.pumpAndSettle();
      final root = tester.getCenter(find.byType(AnimalPicture));
      final partner = tester.getCenter(find.text('Pareja 1'));
      final child = tester.getCenter(find.text('Cría 1'));
      expect(root.dy, partner.dy);
      expect(child.dy, greaterThan(root.dy));
      expect(child.dx, (root.dx + partner.dx) / 2);

      await tester.tap(find.text('Cría 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Nube');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nube'), findsOneWidget);
      expect(find.textContaining('meses aprox.'), findsNothing);
      expect(find.text('Pareja 1'), findsOneWidget);
      await tester.tap(configuredTooltip('Agregar parentesco de Nube'));
      await tester.pumpAndSettle();
      expect(find.text('Cría'), findsNothing);
      final parents = find.widgetWithText(ListTile, 'Progenitores');
      expect(tester.widget<ListTile>(parents).enabled, isFalse);
      await tester.tap(parents);
      await tester.pumpAndSettle();
      expect(find.text('Prog. 1'), findsNothing);
      Navigator.of(tester.element(parents)).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(find.byType(GenealogyRelativeForm), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'Brisa');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(relatives, hasLength(2));
      when(
        () => repository.removeBranchMember(
          'root',
          'persistent-branch',
          'Brisa',
          GenealogyRelationship.child,
          any(),
        ),
      ).thenAnswer(
        (_) async => relatives.removeWhere((child) => child.id == 'Brisa'),
      );
      final brisa = animalNode('Brisa');
      await tester.ensureVisible(brisa);
      await tester.tap(brisa);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(relatives, hasLength(1));
      expect(find.text('Nube'), findsOneWidget);
      expect(find.text('Pareja 1'), findsOneWidget);
      expect(find.text('Pareja 2'), findsNothing);
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      final searchById = find.widgetWithText(ListTile, 'Buscar ID');
      expect(tester.widget<ListTile>(searchById).enabled, isTrue);
      await tester.tap(searchById);
      await tester.pumpAndSettle();
      expect(find.textContaining('Puedes consultar el ID'), findsNothing);
      Navigator.of(
        tester.element(find.byType(GenealogyRelativeForm)),
      ).pop(false);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<GenealogyRelativeForm>(find.byType(GenealogyRelativeForm))
            .title,
        'Pareja 1',
      );
      await tester.enterText(find.byType(EditableText).first, 'Luna');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Nube'), findsOneWidget);
      expect(family.partner!.relationship, GenealogyRelationship.partner);
      expect(family.branch.id, 'persistent-branch');
      expect(relatives.single.id, 'Nube');

      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository);
      expect(find.text('Luna'), findsOneWidget);
      expect(find.textContaining('Nube'), findsOneWidget);
      expect(find.text('Pareja 2'), findsNothing);
    },
  );

  testWidgets(
    'either empty parent discards the pair and allows adding it again',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);
      for (final slot in [1, 2]) {
        await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progenitores'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Prog. $slot'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();
        expect(find.text('Prog. 1'), findsNothing);
        expect(find.text('Prog. 2'), findsNothing);
      }
    },
  );

  testWidgets(
    'discards empty child, partner and sibling slots without creating profiles',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);
      for (final role in ['Cría', 'Pareja', 'Hermano']) {
        await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(role));
        await tester.pumpAndSettle();
        final slot = find.text(role == 'Hermano' ? role : '$role 1');
        await tester.tap(slot);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();
        expect(slot, findsNothing);
      }
    },
  );

  testWidgets(
    'standalone partners have no child draft and parents occupy only two slots',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer(
        (_) async => const [
          GenealogyRelative(
            id: 'p1',
            name: 'Milo',
            relationship: GenealogyRelationship.father,
          ),
          GenealogyRelative(
            id: 'p2',
            name: 'Simba',
            relationship: GenealogyRelationship.father,
          ),
        ],
      );
      await openTree(tester, repository);
      expect(find.text('Prog. 1'), findsNothing);
      expect(find.text('Prog. 2'), findsNothing);
      final rootActions = configuredTooltip('Agregar parentesco de Thor');
      await tester.tap(rootActions);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.title as Text).data),
        ['Progenitores', 'Hermano', 'Pareja', 'Cría'],
      );
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Progenitores'))
            .enabled,
        isFalse,
      );
      await tester.tap(find.text('Cría'));
      await tester.pumpAndSettle();
      expect(find.text('Cría 1'), findsOneWidget);
      await tester.ensureVisible(rootActions);
      await tester.tap(rootActions);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja 1'), findsOneWidget);
      expect(find.text('Pareja 2'), findsOneWidget);
      expect(find.text('Cría 1'), findsOneWidget);
    },
  );

  testWidgets(
    'filling the blue partner keeps the requested child on that couple after reopening',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository);
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cría'));
      await tester.pumpAndSettle();
      for (final (slot, name) in [('Pareja 1', 'Luna'), ('Cría 1', 'Mango')]) {
        await tester.tap(find.text(slot));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agregar detalles'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).first, name);
        await tester.pump();
        tester
            .widget<CustomDateField>(find.byType(CustomDateField).first)
            .onChanged!(DateTime(2020, 1, 1));
        await tester.pump();
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.text(name), findsOneWidget);
        expect(find.text('Pareja 2'), findsNothing);
      }
      expect(family.branch.partner?.name, 'Luna');
      expect(family.branch.children.single.name, 'Mango');
      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository);
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Mango'), findsOneWidget);
      expect(find.text('Pareja 2'), findsNothing);
      expect(configuredTooltip('Agregar cría de Pareja 2'), findsNothing);
    },
  );

  testWidgets('a tree owned by a different tutor exposes no creation actions', (
    tester,
  ) async {
    final repository = _Repository();
    final auth = _AuthBloc();
    when(() => auth.state).thenReturn(AuthSuccess(UserEntity.empty()));
    when(() => auth.stream).thenAnswer((_) => const Stream<AuthState>.empty());
    when(() => repository.tree('root')).thenAnswer(
      (_) async => const [
        GenealogyRelative(
          id: 'child',
          name: 'Mango',
          relationship: GenealogyRelationship.child,
          isManual: true,
        ),
      ],
    );
    await openTree(
      tester,
      repository,
      auth: auth,
      animal: const AnimalModel(
        id: 'root',
        name: 'Thor',
        code: 'AR-F001',
        family: 'Felino',
        species: 'CAT',
        ownerId: 'other-owner',
      ),
    );
    expect(configuredTooltip('Agregar parentesco de Thor'), findsNothing);
    expect(configuredTooltip('Agregar parentesco de Mango'), findsNothing);
    expect(configuredTooltip('Agregar cría de Pareja 1'), findsNothing);
  });

  testWidgets(
    'keeps children with their recorded family after adding a partner or a child',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      di.sl.registerSingleton(await SharedPreferences.getInstance());
      addTearDown(() => di.sl.unregister<SharedPreferences>());
      const animal = AnimalModel(
        id: 'root',
        name: 'Thor',
        code: 'AR-F001',
        family: 'Felino',
        species: 'CAT',
        ownerId: 'tutor',
      );
      final repository = _Repository();
      final family = _FamilyFixture(repository);
      registerFallbackValue(
        const ManualGenealogyRelative(
          name: '',
          relationship: GenealogyRelationship.child,
          sex: null,
          isAlive: true,
        ),
      );
      final first = GenealogyRelative(
        id: 'first-pair',
        relativeAnimalId: 'registered-partner',
        name: 'Madera',
        relationship: GenealogyRelationship.partner,
        createdAt: DateTime(2020),
      );
      final rows = <GenealogyRelative>[
        first,
        const GenealogyRelative(
          id: 'older-child',
          name: 'Sol',
          relationship: GenealogyRelationship.child,
          familyPartnerId: 'registered-partner',
        ),
        const GenealogyRelative(
          id: 'unknown-child',
          name: 'Nube',
          relationship: GenealogyRelationship.child,
        ),
      ];
      when(
        () => repository.tree('root'),
      ).thenAnswer((_) async => List.of(rows));
      when(() => repository.createManual('root', any(), any())).thenAnswer((
        invocation,
      ) async {
        final input =
            invocation.positionalArguments[1] as ManualGenealogyRelative;
        expect(input.familyPartnerId, 'registered-partner');
        rows.add(
          GenealogyRelative(
            id: input.name,
            name: input.name,
            relationship: input.relationship,
            familyPartnerId: input.familyPartnerId,
          ),
        );
        return 'new-child';
      });
      await openTree(tester, repository, animal: animal);

      Finder node(String name) => find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      );
      Offset center(String name) => tester.getCenter(node(name));
      Rect action(String label) => tester.getRect(configuredTooltip(label));
      void checkExistingFamily() {
        expect(
          center('Sol').dx,
          closeTo(action('Agregar cría de Pareja 1').center.dx, 1),
        );
        expect(center('Sol').dy, greaterThan(center('Madera').dy));
        expect(center('Nube').dx, greaterThan(center('Thor').dx));
      }

      checkExistingFamily();

      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja'));
      await tester.pumpAndSettle();
      final secondSlot = find.text('Pareja 3');
      await tester.ensureVisible(secondSlot);
      await tester.tap(secondSlot);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Luna');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      checkExistingFamily();
      expect(center('Sol').dy, lessThan(center('Luna').dy));
      expect(family.partner?.name, 'Luna');

      final newJunction = configuredTooltip('Agregar cría de Pareja 3');
      await tester.ensureVisible(newJunction);
      await tester.tap(newJunction);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(find.text('Cría con Luna'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'Mango');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      checkExistingFamily();
      expect(
        center('Mango').dx,
        closeTo(action('Agregar cría de Pareja 3').center.dx, 1),
      );
      expect(center('Mango').dy, greaterThan(center('Luna').dy));

      final firstJunction = configuredTooltip('Agregar cría de Pareja 1');
      await tester.ensureVisible(firstJunction);
      await tester.tap(firstJunction);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      expect(find.text('Cría con Madera'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'Pino');
      await tester.pump();
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020, 1, 1));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        rows.singleWhere((item) => item.name == 'Pino').familyPartnerId,
        'registered-partner',
      );
      expect(center('Pino').dy, center('Sol').dy);
      expect(center('Pino').dy, lessThan(center('Mango').dy));
      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository, animal: animal);
      expect(center('Pino').dy, center('Sol').dy);
      expect(
        center('Mango').dx,
        closeTo(action('Agregar cría de Pareja 3').center.dx, 1),
      );
      expect(find.text('Pareja 4'), findsNothing);
    },
  );

  for (final (searchById, sameOwner) in [
    (false, false),
    (true, true),
    (true, false),
  ]) {
    testWidgets(
      'fills the entire branch from one menu (search: $searchById, own: $sameOwner)',
      (tester) async {
        final repository = _Repository();
        final family = _FamilyFixture(repository)..id = 'persistent-branch';
        family.children.addAll(const [
          GenealogyRelative(
            id: 'manual-child',
            name: 'Cría 1',
            isManual: true,
            relationship: GenealogyRelationship.child,
            parentIds: ['root'],
          ),
          GenealogyRelative(
            id: 'registered-child',
            relativeAnimalId: 'registered-child',
            name: 'Toro 3',
            relationship: GenealogyRelationship.child,
            parentIds: ['root'],
          ),
        ]);
        when(() => repository.tree('root')).thenAnswer((_) async => []);
        when(() => repository.suggestAnimals('root', 'AR-F')).thenAnswer(
          (_) async => [
            GenealogyCandidate(
              species: 'CAT',
              id: 'luna',
              name: 'Luna',
              code: 'AR-F018',
              sameOwner: sameOwner,
            ),
          ],
        );
        when(
          () => repository.requestBranchPartner(
            'root',
            'persistent-branch',
            'luna',
            any(),
          ),
        ).thenAnswer((_) async {});

        await openTree(tester, repository);
        await tester.tap(find.text('Pareja 1'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(searchById ? 'Buscar ID' : 'Agregar detalles'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(GenealogyRelativeForm), findsOneWidget);
        expect(find.textContaining('Selecciona la cría'), findsNothing);

        if (searchById) {
          await tester.enterText(find.byType(EditableText), 'f');
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Luna'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Agregar'));
        } else {
          await tester.enterText(find.byType(EditableText).first, 'Luna');
          tester
              .widget<CustomDateField>(find.byType(CustomDateField).first)
              .onChanged!(DateTime(2020, 1, 1));
          await tester.pump();
          await tester.tap(find.text('Guardar'));
        }
        await tester.pumpAndSettle();

        if (searchById) {
          verify(
            () => repository.requestBranchPartner(
              'root',
              'persistent-branch',
              'luna',
              any(),
            ),
          ).called(1);
        } else {
          final member =
              verify(
                    () => repository.addBranchMember(
                      'root',
                      'persistent-branch',
                      captureAny(),
                      any(),
                      partner: true,
                      childAnimalId: 'registered-child',
                    ),
                  ).captured.single
                  as GenealogyMemberInput;
          expect(
            searchById ? member.animalId : member.manual?.name,
            searchById ? 'luna' : 'Luna',
          );
        }
        expect(find.byType(GenealogyRelativeForm), findsNothing);
      },
    );
  }

  for (final searchById in [false, true]) {
    testWidgets('opens the independent sibling form (search: $searchById)', (
      tester,
    ) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      await openTree(tester, repository);

      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hermano'));
      await tester.pumpAndSettle();
      expect(find.text('Agregar detalles'), findsNothing);
      expect(find.text('Buscar ID'), findsNothing);
      final slot = find.text('Hermano');
      expect(slot, findsOneWidget);
      expect(
        tester.getCenter(slot).dx,
        lessThan(tester.getCenter(find.text('Thor')).dx),
      );
      await tester.tap(slot);
      await tester.pumpAndSettle();
      expect(find.text('Eliminar'), findsOneWidget);
      await tester.tap(
        find.text(searchById ? 'Buscar ID' : 'Agregar detalles'),
      );
      await tester.pumpAndSettle();

      final form = tester.widget<GenealogyRelativeForm>(
        find.byType(GenealogyRelativeForm),
      );
      expect(form.relationship, GenealogyRelationship.sibling);
      expect(form.searchById, searchById);
      expect(form.linkUnavailable, isFalse);
      expect(form.anchorId, isNull);
      expect(form.parents, isEmpty);
    });
  }

  testWidgets(
    'guardar un hermano reemplaza el círculo y permite ampliar su rama',
    (tester) async {
      final repository = _Repository();
      final rows = <GenealogyRelative>[];
      when(
        () => repository.tree('root'),
      ).thenAnswer((_) async => List.of(rows));
      when(() => repository.createManual('root', any(), any())).thenAnswer((
        invocation,
      ) async {
        final input =
            invocation.positionalArguments[1] as ManualGenealogyRelative;
        expect(input.relationship, GenealogyRelationship.sibling);
        expect(input.anchorId, isNull);
        rows.add(
          GenealogyRelative(
            id: 'brother',
            name: input.name,
            relationship: input.relationship,
            treeAnimalId: 'root',
            isManual: true,
          ),
        );
        return 'brother';
      });
      await openTree(tester, repository);
      Future<void> openSibling(String name) async {
        await tester.tap(configuredTooltip('Agregar parentesco de $name'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hermano'));
        await tester.pumpAndSettle();
        expect(find.text('Agregar detalles'), findsNothing);
        await tester.tap(find.text('Hermano'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agregar detalles'));
        await tester.pumpAndSettle();
      }

      await openSibling('Thor');
      await tester.enterText(find.byType(EditableText).first, 'Pino');
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Pino'), findsOneWidget);
      expect(find.text('Hermano'), findsNothing);
      await openSibling('Pino');
      final form = tester.widget<GenealogyRelativeForm>(
        find.byType(GenealogyRelativeForm),
      );
      expect(form.anchorId, 'brother');
      expect(form.relationship, GenealogyRelationship.sibling);
    },
  );

  for (final startsWithRange in [false, true]) {
    testWidgets(
      'edits the birth date mode (starts with range: $startsWithRange)',
      (tester) async {
        final repository = _Repository();
        Map<String, Object?>? changes;
        when(
          () => repository.updateManual('root', 'sibling', any()),
        ).thenAnswer((call) async {
          changes = call.positionalArguments[2] as Map<String, Object?>;
        });
        final date = DateTime(2024, 5, 12);
        await tester.pumpWidget(
          MaterialApp(
            home: GenealogyRelativeForm(
              animal: _animal,
              repository: repository,
              relationship: GenealogyRelationship.sibling,
              title: 'Hermano',
              searchById: false,
              editing: GenealogyRelative(
                id: 'sibling',
                treeAnimalId: 'root',
                name: 'Pelos',
                relationship: GenealogyRelationship.sibling,
                isManual: true,
                birthDate: startsWithRange ? null : date,
                approximateAgeMinMonths: startsWithRange ? 5 : null,
                approximateAgeMaxMonths: startsWithRange ? 5 : null,
              ),
            ),
          ),
        );
        final toggle = find.text('No sé la fecha exacta');
        final ranges = find.byType(AppDropdown<(int, int)>);
        if (startsWithRange) {
          expect(tester.widget<AppDropdown<(int, int)>>(ranges).value, (5, 5));
        }
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        if (startsWithRange) {
          expect(ranges, findsNothing);
          tester
              .widget<CustomDateField>(find.byType(CustomDateField).first)
              .onChanged!(date);
        } else {
          final dropdown = tester.widget<AppDropdown<(int, int)>>(ranges);
          expect(dropdown.value, isNull);
          expect(
            dropdown.items,
            AnimalModel.approximateAgeRanges.values.toList(),
          );
          dropdown.onChanged!((0, 6));
        }
        await tester.pumpAndSettle();
        final save = find.text('Guardar cambios');
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(
          changes,
          startsWithRange
              ? {'birthDate': '2024-05-12'}
              : {
                  'unknownBirthDate': true,
                  'approximateAgeMinMonths': 0,
                  'approximateAgeMaxMonths': 6,
                },
        );
      },
    );
  }

  testWidgets('places independent siblings left of Thor and his partner', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer(
      (_) async => [
        for (final (name, relationship) in [
          ('Progenitor', GenealogyRelationship.father),
          ('Luna', GenealogyRelationship.partner),
          ('Pelos', GenealogyRelationship.sibling),
          ('Milu', GenealogyRelationship.sibling),
        ])
          GenealogyRelative(
            id: name,
            name: name,
            relationship: relationship,
            isManual: true,
          ),
      ],
    );
    await openTree(tester, repository);

    Offset position(String name) => tester.getCenter(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      ),
    );
    final root = position('Thor');
    expect(position('Pelos').dy, root.dy);
    expect(position('Milu').dy, root.dy);
    expect(position('Milu').dx, lessThan(position('Pelos').dx));
    expect(position('Pelos').dx, lessThan(root.dx));
    expect(position('Luna').dx, greaterThan(root.dx));
  });

  testWidgets(
    'server branch IDs preserve siblings when one blue partner is filled',
    (tester) async {
      final repository = _Repository();
      var filled = false;
      when(() => repository.tree('root')).thenAnswer(
        (_) async => [
          if (filled)
            const GenealogyRelative(
              id: 'manual-luna',
              name: 'Luna',
              relationship: GenealogyRelationship.partner,
              familyBranchId: 'branch-a',
              isManual: true,
            ),
          for (final (name, branch, day) in [
            ('Mía', 'branch-b', 3),
            ('Lilo', 'branch-a', 1),
            ('Mango', 'branch-a', 2),
          ])
            GenealogyRelative(
              id: name,
              name: name,
              relationship: GenealogyRelationship.child,
              isManual: true,
              familyBranchId: branch,
              createdAt: DateTime.utc(2026, 1, day),
            ),
        ],
      );
      for (final completePartner in [false, true]) {
        filled = completePartner;
        await openTree(tester, repository);
        expect(find.text('Pareja 1'), filled ? findsNothing : findsOneWidget);
        expect(find.text('Luna'), filled ? findsOneWidget : findsNothing);
        expect(find.text('Pareja 2'), findsOneWidget);
        expect(find.text('Pareja 3'), findsNothing);
        expect(configuredTooltip('Agregar cría de Pareja 1'), findsOneWidget);
        expect(configuredTooltip('Agregar cría de Pareja 2'), findsOneWidget);
        final lilo = tester.getCenter(find.text('Lilo'));
        final mango = tester.getCenter(find.text('Mango'));
        final mia = tester.getCenter(find.text('Mía'));
        expect(lilo.dy, closeTo(mango.dy, 1));
        expect(mia.dy, greaterThan(mango.dy));
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  for (final ownedChild in [true, false]) {
    testWidgets(
      'reopens a confirmed couple from server links when child ownership is $ownedChild',
      (tester) async {
        final repository = _Repository();
        const couple = GenealogyRelative(
          id: 'pair-link',
          relativeAnimalId: 'partner',
          name: 'Luna',
          code: 'AR-F012',
          relationship: GenealogyRelationship.partner,
        );
        const child = GenealogyRelative(
          id: 'child-link',
          relativeAnimalId: 'child',
          name: 'Mango',
          code: 'AR-F013',
          relationship: GenealogyRelationship.child,
        );
        var includePartnerId = true;
        when(() => repository.tree('root')).thenAnswer(
          (_) async => [
            couple,
            if (includePartnerId)
              const GenealogyRelative(
                id: 'child-link',
                relativeAnimalId: 'child',
                name: 'Mango',
                code: 'AR-F013',
                relationship: GenealogyRelationship.child,
                familyPartnerId: 'partner',
              )
            else
              child,
          ],
        );
        when(() => repository.findAnimal('root', 'AR-F012')).thenAnswer(
          (_) async => const GenealogyCandidate(
            species: 'CAT',
            id: 'partner',
            name: 'Luna',
            code: 'AR-F012',
            sameOwner: true,
          ),
        );
        when(() => repository.findAnimal('root', 'AR-F013')).thenAnswer(
          (_) async => GenealogyCandidate(
            species: 'CAT',
            id: 'child',
            name: 'Mango',
            code: 'AR-F013',
            sameOwner: ownedChild,
          ),
        );
        when(() => repository.tree('child')).thenAnswer(
          (_) async => const [
            GenealogyRelative(
              id: 'p1',
              relativeAnimalId: 'root',
              name: 'Thor',
              relationship: GenealogyRelationship.father,
            ),
            GenealogyRelative(
              id: 'p2',
              relativeAnimalId: 'partner',
              name: 'Luna',
              relationship: GenealogyRelationship.mother,
            ),
          ],
        );
        when(
          () => repository.confirmedChildIds('partner'),
        ).thenAnswer((_) async => {'child'});
        await openTree(tester, repository);
        verifyNever(() => repository.tree('child'));
        verifyNever(() => repository.confirmedChildIds('partner'));
        await tester.pumpWidget(const SizedBox.shrink());
        includePartnerId = false;
        await openTree(tester, repository);
        expect(find.text('Luna'), findsOneWidget);
        expect(find.text('Mango'), findsOneWidget);
        expect(find.text('Pareja 2'), findsNothing);
        final junction = tester.getCenter(
          configuredTooltip('Agregar cría de Pareja 1'),
        );
        final node = find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == 'Mango',
        );
        expect(tester.getCenter(node).dx, closeTo(junction.dx, 1));
        if (ownedChild) {
          verifyNever(() => repository.confirmedChildIds('partner'));
        } else {
          verifyNever(() => repository.tree('child'));
          verify(() => repository.confirmedChildIds('partner')).called(1);
        }
      },
    );
  }

  testWidgets('only the couple with a registered parent can add children', (
    tester,
  ) async {
    final repository = _Repository();
    final family = _FamilyFixture(repository)..id = 'persistent-branch';
    family.partner = const GenealogyRelative(
      id: 'luna',
      name: 'Luna',
      relationship: GenealogyRelationship.partner,
      isManual: true,
      treeAnimalId: 'root',
    );
    when(
      () => repository.requestFamilyChild(
        'root',
        any(),
        any(),
        branchId: 'persistent-branch',
      ),
    ).thenAnswer((_) async {});
    const candidate = GenealogyCandidate(
      species: 'CAT',
      id: 'registered-child',
      name: 'Mango',
      code: 'AR-F018',
      sameOwner: false,
    );
    const ownedChild = GenealogyCandidate(
      species: 'CAT',
      id: 'Pino',
      name: 'Pino',
      code: 'AR-F019',
      sameOwner: true,
    );
    final anchoredRelatives = <GenealogyRelative>[];
    registerFallbackValue(
      const ManualGenealogyRelative(
        name: '',
        relationship: GenealogyRelationship.child,
        sex: null,
        isAlive: true,
      ),
    );
    when(() => repository.tree('root')).thenAnswer(
      (_) async => [
        ...anchoredRelatives,
        for (final child in family.children)
          if (child.relativeAnimalId case final id?)
            GenealogyRelative(
              id: 'link-$id',
              relativeAnimalId: id,
              name: child.name,
              relationship: GenealogyRelationship.child,
            ),
      ],
    );
    when(
      () => repository.suggestAnimals('root', 'AR-F'),
    ).thenAnswer((_) async => [candidate, ownedChild]);
    when(() => repository.createManual('root', any(), any())).thenAnswer((
      call,
    ) async {
      final input = call.positionalArguments[1] as ManualGenealogyRelative;
      expect(input.anchorId, 'Brisa');
      expect(input.relationship, GenealogyRelationship.partner);
      anchoredRelatives.add(
        GenealogyRelative(
          id: 'nube',
          name: input.name,
          isManual: true,
          relationship: input.relationship,
          anchorId: input.anchorId,
        ),
      );
      return 'nube';
    });

    Future<void> saveDetails(String name) async {
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, name);
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
    }

    await openTree(tester, repository);
    await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar ID'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'f');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mango'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    final requested =
        verify(
              () => repository.requestFamilyChild(
                'root',
                captureAny(),
                any(),
                branchId: 'persistent-branch',
              ),
            ).captured.single
            as GenealogyMemberInput;
    expect(requested.animalId, candidate.id);
    expect(find.text('Vincular con un progenitor'), findsNothing);
    verifyNever(
      () => repository.link(
        'root',
        candidate,
        GenealogyRelationship.child,
        any(),
      ),
    );
    expect(family.children, isEmpty);
    await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar ID'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'f');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pino'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(family.branch.id, 'persistent-branch');
    expect(family.children.single.relativeAnimalId, ownedChild.id);
    expect(find.text('Pino'), findsOneWidget);
    expect(configuredTooltip('Agregar cría de Pareja 2'), findsNothing);
    verifyNever(
      () => repository.link(
        'root',
        ownedChild,
        GenealogyRelationship.child,
        any(),
      ),
    );

    await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
    await tester.pumpAndSettle();
    await saveDetails('Brisa');
    expect(
      family.children.map((child) => child.name),
      containsAll(['Pino', 'Brisa']),
    );
    expect(configuredTooltip('Agregar cría de Pareja 1'), findsOneWidget);

    final brisa = configuredTooltip('Agregar parentesco de Brisa');
    await tester.ensureVisible(brisa);
    await tester.tap(brisa);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Cría'), findsNothing);
    await tester.tap(find.text('Pareja'));
    await tester.pumpAndSettle();
    final manualJunction = configuredTooltip(
      'Agregar cría de Pareja 1 de Brisa',
    );
    expect(manualJunction, findsNothing);
    final partnerSlot = find.text('Pareja 1');
    await tester.ensureVisible(partnerSlot);
    await tester.tap(partnerSlot);
    await tester.pumpAndSettle();
    await saveDetails('Nube');
    expect(find.text('Nube'), findsOneWidget);
    expect(manualJunction, findsNothing);
    expect(configuredTooltip('Agregar cría de Pareja 1'), findsOneWidget);
  });

  testWidgets('a legacy manual partner cannot create a detached link by code', (
    tester,
  ) async {
    final repository = _Repository();
    const candidate = GenealogyCandidate(
      species: 'CAT',
      id: 'child',
      name: 'Pino',
      code: 'AR-F019',
      sameOwner: true,
    );
    when(() => repository.tree('root')).thenAnswer(
      (_) async => const [
        GenealogyRelative(
          id: 'manual-partner',
          name: 'Luna',
          relationship: GenealogyRelationship.partner,
          isManual: true,
        ),
      ],
    );
    when(
      () => repository.suggestAnimals('root', 'AR-F'),
    ).thenAnswer((_) async => [candidate]);

    await openTree(tester, repository);
    await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar ID'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'f');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pino'));
    await tester.pumpAndSettle();
    final save = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Agregar'),
    );
    expect(save.onPressed, isNull);
    expect(find.textContaining('tres animales'), findsNothing);
    verifyNever(
      () => repository.link(
        'root',
        candidate,
        GenealogyRelationship.child,
        any(),
      ),
    );
  });

  testWidgets(
    'a registered child from my account requests approval from the confirmed partner',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository)..id = 'persistent-branch';
      family.partner = const GenealogyRelative(
        id: 'luna',
        relativeAnimalId: 'luna',
        name: 'Luna',
        code: 'AR-F020',
        relationship: GenealogyRelationship.partner,
      );
      const ownChild = GenealogyCandidate(
        species: 'CAT',
        id: 'child',
        name: 'Mango',
        code: 'AR-F021',
        sameOwner: true,
      );
      const externalChild = GenealogyCandidate(
        species: 'CAT',
        id: 'external',
        name: 'Pino',
        code: 'AR-F022',
        sameOwner: false,
      );
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      when(() => repository.findAnimal('root', 'AR-F020')).thenAnswer(
        (_) async => const GenealogyCandidate(
          species: 'CAT',
          id: 'luna',
          name: 'Luna',
          code: 'AR-F020',
          sameOwner: false,
        ),
      );
      when(
        () => repository.suggestAnimals('root', 'AR-F'),
      ).thenAnswer((_) async => [ownChild, externalChild]);
      when(
        () => repository.requestFamilyChild(
          'root',
          any(),
          any(),
          branchId: 'persistent-branch',
        ),
      ).thenAnswer((call) async {
        final child = call.positionalArguments[1] as GenealogyMemberInput;
        expect(child.animalId, anyOf(ownChild.id, externalChild.id));
      });

      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      expect(find.text('Cría con Luna'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'f');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pino'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      verify(
        () => repository.requestFamilyChild(
          'root',
          any(),
          any(),
          branchId: 'persistent-branch',
        ),
      ).called(1);
      await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar ID'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'f');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mango'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      verify(
        () => repository.requestFamilyChild(
          'root',
          any(),
          any(),
          branchId: 'persistent-branch',
        ),
      ).called(1);
      expect(family.children, isEmpty);
      expect(find.byType(GenealogyRelativeForm), findsNothing);
    },
  );

  testWidgets('an existing child links to the partner through ID search', (
    tester,
  ) async {
    final repository = _Repository();
    final family = _FamilyFixture(repository)..id = 'persistent-branch';
    family.partner = const GenealogyRelative(
      id: 'luna',
      name: 'Luna',
      isManual: true,
      relationship: GenealogyRelationship.partner,
    );
    family.children.add(
      const GenealogyRelative(
        id: 'child-link',
        relativeAnimalId: 'mango',
        name: 'Mango',
        relationship: GenealogyRelationship.child,
        parentIds: ['root'],
      ),
    );
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    when(() => repository.suggestAnimals('root', 'AR-F')).thenAnswer(
      (_) async => const [
        GenealogyCandidate(
          species: 'CAT',
          id: 'mango',
          name: 'Mango',
          code: 'AR-F018',
          sameOwner: true,
        ),
      ],
    );
    when(
      () => repository.requestFamilyChild(
        'root',
        any(),
        any(),
        branchId: 'persistent-branch',
        linkExistingChild: true,
      ),
    ).thenAnswer((_) async {});

    await openTree(tester, repository);
    await tester.tap(animalNode('Mango'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => (tile.title as Text).data),
      ['Ver detalles', 'Eliminar'],
    );
    Navigator.of(tester.element(find.byType(ListTile).first)).pop();
    await tester.pumpAndSettle();
    await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar ID'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'f');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mango'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    final input =
        verify(
              () => repository.addBranchMember(
                'root',
                'persistent-branch',
                captureAny(),
                any(),
                partner: false,
              ),
            ).captured.single
            as GenealogyMemberInput;
    expect(input.animalId, 'mango');
    expect(find.byType(GenealogyRelativeForm), findsNothing);
  });

  testWidgets(
    'removing a registered partner restores the blue slot and keeps the child',
    (tester) async {
      final repository = _Repository();
      const root = GenealogyRelative(
        id: 'root',
        relativeAnimalId: 'root',
        name: 'Thor',
        relationship: GenealogyRelationship.partner,
      );
      const partner = GenealogyRelative(
        id: 'luna',
        relativeAnimalId: 'luna',
        name: 'Luna',
        relationship: GenealogyRelationship.partner,
      );
      const child = GenealogyRelative(
        id: 'mango',
        relativeAnimalId: 'mango',
        name: 'Mango',
        relationship: GenealogyRelationship.child,
        parentIds: ['root', 'luna'],
      );
      var removed = false;
      when(
        () => repository.tree('root'),
      ).thenAnswer((_) async => [if (!removed) partner, child]);
      when(() => repository.familyBranches('root')).thenAnswer(
        (_) async => [
          PersistentGenealogyBranch(
            id: 'family',
            root: root,
            partner: partner,
            children: [child],
            revision: removed ? '2' : '1',
            partnershipEnded: removed,
          ),
        ],
      );
      when(
        () => repository.removeBranchMember(
          'root',
          'family',
          'luna',
          GenealogyRelationship.partner,
          any(),
        ),
      ).thenAnswer((_) async => removed = true);

      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Opciones de Luna'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '¿Está seguro de que desea eliminar a Luna del árbol genealógico?',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Esta acción también eliminará todos los lazos genealógicos '
          'que dependan de este vínculo.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
      await tester.pumpAndSettle();
      verify(
        () => repository.removeBranchMember(
          'root',
          'family',
          'luna',
          GenealogyRelationship.partner,
          any(),
        ),
      ).called(1);
      verifyNever(
        () => repository.unlink('root', 'mango', GenealogyRelationship.child),
      );
      expect(find.text('Luna'), findsNothing);
      expect(find.text('Pareja 1'), findsOneWidget);
      expect(find.textContaining('Pareja anterior'), findsNothing);
      final addChild = configuredTooltip('Agregar cría de Pareja 1');
      expect(addChild, findsOneWidget);
      await tester.tap(addChild);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El servidor cerró esta rama'),
        findsOneWidget,
      );
      expect(find.text('Mango'), findsOneWidget);
      final drawing = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      final dynamic painter = drawing.painter;
      final lines = painter.lines as List<(Offset, Offset)>;
      final couple = lines.first;
      final middle = (couple.$1 + couple.$2) / 2;
      final descending = lines.where((line) => line.$2.dy > line.$1.dy);
      expect(descending.first.$1, middle);
      expect(descending.last.$2.dx, middle.dx);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Esta rama conserva'), findsOneWidget);
    },
  );

  for (final photoSource in [
    'lookup',
    'connected',
    'manual',
    'expired-registered',
  ]) {
    testWidgets(
      'loads the same relative photo in tree and detail from $photoSource',
      (tester) async {
        final repository = _Repository();
        const photo = 'https://photos.example.invalid/current-nephew';
        const expired = 'https://photos.example.invalid/expired-nephew';
        const root = GenealogyRelative(
          id: 'root',
          relativeAnimalId: 'root',
          name: 'Thor',
          relationship: GenealogyRelationship.child,
        );
        const sibling = GenealogyRelative(
          id: 'sibling',
          relativeAnimalId: 'sibling',
          name: 'Hermana',
          relationship: GenealogyRelationship.child,
        );
        final manual = photoSource == 'manual';
        final nephew = GenealogyRelative(
          id: 'nephew',
          relativeAnimalId: manual ? null : 'nephew',
          name: 'Sobrino',
          code: manual ? null : 'AR-F055',
          isManual: manual,
          treeAnimalId: 'sibling',
          familyBranchId: 'sibling-family',
          parentIds: const ['sibling'],
          relationship: GenealogyRelationship.child,
          profilePictureUrl: manual || photoSource == 'expired-registered'
              ? expired
              : null,
          readOnly: true,
        );
        when(() => repository.tree('root')).thenAnswer((_) async => []);
        when(() => repository.familyBranches('root')).thenAnswer(
          (_) async => const [
            PersistentGenealogyBranch(
              id: 'birth',
              revision: '1',
              root: GenealogyRelative(
                id: 'parent',
                relativeAnimalId: 'parent',
                name: 'Progenitor',
                relationship: GenealogyRelationship.parent,
              ),
              children: [root, sibling],
            ),
          ],
        );
        when(() => repository.connected('root', 'sibling')).thenAnswer(
          (_) async => (
            relatives: <GenealogyRelative>[],
            branches: [
              PersistentGenealogyBranch(
                id: 'sibling-family',
                root: sibling,
                children: [nephew],
                revision: '1',
              ),
            ],
          ),
        );
        when(() => repository.findAnimal('root', 'AR-F055')).thenAnswer(
          (_) async => photoSource == 'lookup'
              ? const GenealogyCandidate(
                  species: 'CAT',
                  id: 'nephew',
                  name: 'Sobrino',
                  code: 'AR-F055',
                  sameOwner: false,
                  profilePictureUrl: photo,
                )
              : null,
        );
        const profile = GenealogyRelative(
          id: 'nephew',
          relativeAnimalId: 'nephew',
          name: 'Sobrino',
          code: 'AR-F055',
          relationship: GenealogyRelationship.child,
          profilePictureUrl: photo,
          readOnly: true,
        );
        when(
          () => repository.connectedDetail('root', 'nephew', via: ['sibling']),
        ).thenAnswer((_) async => profile);
        when(
          () => repository.manualDetails(
            'root',
            'nephew',
            familyBranchId: 'sibling-family',
            connectedAnimalId: 'sibling',
            via: [],
          ),
        ).thenAnswer(
          (_) async => (
            relative: const GenealogyRelative(
              id: 'nephew',
              name: 'Sobrino',
              isManual: true,
              readOnly: true,
              treeAnimalId: 'sibling',
              familyBranchId: 'sibling-family',
              relationship: GenealogyRelationship.child,
              profilePictureUrl: photo,
            ),
            photoValidity: const Duration(seconds: 30),
          ),
        );
        await openTree(tester, repository);
        final circle = animalNode('Sobrino');
        Finder imageAt(Finder parent, String url) => find.descendant(
          of: parent,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url == url,
          ),
        );
        if ((manual || photoSource == 'expired-registered') &&
            imageAt(circle, expired).evaluate().isNotEmpty) {
          final image = imageAt(circle, expired);
          tester.widget<Image>(image).errorBuilder!(
            tester.element(image),
            Exception('Expired URL'),
            StackTrace.current,
          );
          await tester.pump();
          await tester.pumpAndSettle();
        }
        expect(imageAt(circle, photo), findsOneWidget);
        await Scrollable.ensureVisible(tester.element(circle), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(circle);
        await tester.pumpAndSettle();
        expect(
          imageAt(find.byType(GenealogyRegisteredDetail), photo),
          findsOneWidget,
        );
        await tester.tap(find.text('Atrás'));
        await tester.pumpAndSettle();
      },
    );
  }

  for (final responseMode in [
    'full',
    'summary',
    'missing',
    'unavailable',
    'denied',
  ]) {
    testWidgets(
      'opens a nephew with complete profile data (response: $responseMode)',
      (tester) async {
        final repository = _Repository();
        const root = GenealogyRelative(
          id: 'root',
          relativeAnimalId: 'root',
          name: 'Thor',
          relationship: GenealogyRelationship.child,
        );
        const sibling = GenealogyRelative(
          id: 'sibling',
          relativeAnimalId: 'sibling',
          name: 'Hermana',
          relationship: GenealogyRelationship.child,
        );
        const nephew = GenealogyRelative(
          id: 'nephew',
          relativeAnimalId: 'nephew',
          name: 'Sobrino',
          code: 'AR-F055',
          relationship: GenealogyRelationship.child,
          parentIds: ['sibling'],
        );
        const birth = PersistentGenealogyBranch(
          id: 'birth',
          root: GenealogyRelative(
            id: 'parent',
            relativeAnimalId: 'parent',
            name: 'Progenitor',
            relationship: GenealogyRelationship.parent,
          ),
          children: [root, sibling],
          revision: '1',
        );
        const family = PersistentGenealogyBranch(
          id: 'sibling-family',
          root: sibling,
          children: [nephew],
          revision: '1',
        );
        when(() => repository.tree('root')).thenAnswer((_) async => []);
        when(
          () => repository.familyBranches('root'),
        ).thenAnswer((_) async => [birth]);
        when(() => repository.connected('root', 'sibling')).thenAnswer(
          (_) async => (relatives: <GenealogyRelative>[], branches: [family]),
        );
        when(
          () => repository.connected('root', 'nephew', via: ['sibling']),
        ).thenThrow(const FormatException('Family unavailable'));
        when(() => repository.findAnimal('root', 'AR-F055')).thenAnswer(
          (_) async => const GenealogyCandidate(
            species: 'CAT',
            id: 'nephew',
            code: 'AR-F055',
            name: 'Sobrino',
            sameOwner: false,
            ownerName: 'Tutora del sobrino',
            sex: 'MALE',
          ),
        );
        when(
          () => repository.connectedDetail('root', 'nephew', via: ['sibling']),
        ).thenAnswer(
          (_) async => GenealogyRelative(
            id: 'nephew',
            relativeAnimalId: 'nephew',
            name: 'Sobrino',
            relationship: GenealogyRelationship.child,
            tutorName: responseMode == 'summary' ? null : 'Tutora del sobrino',
            sex: responseMode == 'summary' ? null : 'MALE',
            readOnly: true,
          ),
        );
        if (['missing', 'unavailable', 'denied'].contains(responseMode)) {
          when(
            () =>
                repository.connectedDetail('root', 'nephew', via: ['sibling']),
          ).thenThrow(
            ApiException(
              statusCode: responseMode == 'denied' ? 403 : 404,
              message: 'Connected genealogy was not found',
            ),
          );
        }
        if (responseMode == 'unavailable') {
          when(
            () => repository.findAnimal('root', 'AR-F055'),
          ).thenAnswer((_) async => null);
        }
        await openTree(tester, repository);
        clearInteractions(repository);
        final circle = animalNode('Sobrino');
        expect(circle, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(circle), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(circle);
        await tester.pumpAndSettle();
        if (['unavailable', 'denied'].contains(responseMode)) {
          expect(
            find.text('No tienes acceso a la ficha de este familiar.'),
            findsOneWidget,
          );
          expect(find.text('Tutora del sobrino'), findsNothing);
          if (responseMode == 'denied') {
            verifyNever(() => repository.findAnimal('root', 'AR-F055'));
          }
        } else {
          expect(find.text('Tutora del sobrino'), findsOneWidget);
          expect(find.text('Macho'), findsOneWidget);
          expect(find.text('AR-F055'), findsOneWidget);
          expect(
            tester
                .widget<GenealogyRegisteredDetail>(
                  find.byType(GenealogyRegisteredDetail),
                )
                .animal
                .readOnly,
            isTrue,
          );
        }
        verify(
          () => repository.connectedDetail('root', 'nephew', via: ['sibling']),
        ).called(1);
      },
    );
  }

  testWidgets('shares sibling unions and in-law branches across profiles', (
    tester,
  ) async {
    final repository = _Repository();
    GenealogyRelative member(String id, String name, [List<String>? parents]) =>
        GenealogyRelative(
          id: id,
          relativeAnimalId: id,
          name: name,
          parentIds: parents,
          relationship: parents == null
              ? GenealogyRelationship.partner
              : GenealogyRelationship.child,
        );
    final father = member('father', 'Papá');
    final secondFather = member('second-father', 'Orion');
    final luna = member('luna', 'Luna', ['father']);
    final negro = member('negro', 'Negro', ['father']);
    final sol = member('sol', 'Sol', ['second-father']);
    final offspring = member('offspring', 'Nube', ['luna', 'negro']);
    final branches = [
      PersistentGenealogyBranch(
        id: 'siblings',
        root: father,
        children: [luna, negro],
        revision: '1',
      ),
      PersistentGenealogyBranch(
        id: 'other-family',
        root: secondFather,
        children: [sol],
        revision: '1',
      ),
      PersistentGenealogyBranch(
        id: 'sibling-union',
        root: luna,
        partner: negro,
        children: [offspring],
        revision: '1',
      ),
      PersistentGenealogyBranch(
        id: 'other-union',
        root: luna,
        partner: sol,
        children: const [],
        revision: '1',
      ),
    ];
    List<Offset>? expectedPositions;
    List<(Offset, Offset)>? expectedLines;
    for (final (viewer, animal) in [luna, negro, sol].indexed) {
      final id = animal.id;
      when(() => repository.tree(id)).thenAnswer((_) async => []);
      when(() => repository.familyBranches(id)).thenAnswer(
        (_) async => viewer.isEven ? branches : branches.reversed.toList(),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(
        tester,
        repository,
        animal: AnimalModel(
          id: id,
          name: animal.name,
          code: 'AR-F010',
          family: 'Felino',
          species: 'CAT',
        ),
      );
      final origin = tester.getCenter(animalNode('Papá'));
      final positions = [
        for (final member in [
          father,
          secondFather,
          luna,
          negro,
          sol,
          offspring,
        ])
          for (final element in animalNode(member.name).evaluate())
            tester.getCenter(
                  find.byElementPredicate((candidate) => candidate == element),
                ) -
                origin,
      ];
      expectedPositions ??= positions;
      expect(positions, expectedPositions);
      expect(animalNode('Negro'), findsNWidgets(2));
      expect(animalNode('Sol'), findsNWidgets(2));
      expect(configuredTooltip('Mismo animal'), findsNWidgets(2));
      final paint = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      final lines = (paint.painter as dynamic).lines as List<(Offset, Offset)>;
      expectedLines ??= lines;
      expect(lines, expectedLines);

      if (id == 'luna') {
        when(
          () => repository.connectedDetail(
            id,
            negro.relativeAnimalId!,
            via: any(named: 'via'),
          ),
        ).thenAnswer((_) async => negro);
        await tester.ensureVisible(animalNode('Negro').last);
        await tester.tap(animalNode('Negro').last);
        await tester.pumpAndSettle();
        expect(find.byType(GenealogyRegisteredDetail), findsOneWidget);
        expect(find.text('Parentescos'), findsNothing);
        expect(find.text('Hermano/a · Pareja'), findsNothing);
      }
      if (id == 'sol') {
        when(
          () => repository.connectedDetail(
            id,
            father.relativeAnimalId!,
            via: any(named: 'via'),
          ),
        ).thenAnswer((_) async => father);
        await tester.ensureVisible(animalNode('Papá'));
        await tester.tap(animalNode('Papá'));
        await tester.pumpAndSettle();
        expect(find.byType(GenealogyRegisteredDetail), findsOneWidget);
        expect(find.text('Parentescos'), findsNothing);
        expect(find.text('Suegro/a'), findsNothing);
      }
    }
  });

  for (final initiator in [null, 'mother', 'root']) {
    testWidgets('draws a parent and child union with initiator $initiator', (
      tester,
    ) async {
      final repository = _Repository();
      const mother = GenealogyRelative(
        id: 'mother',
        relativeAnimalId: 'mother',
        name: 'Vaca',
        code: 'AR-B001',
        relationship: GenealogyRelationship.mother,
      );
      const child = GenealogyRelative(
        id: 'root',
        relativeAnimalId: 'root',
        name: 'Thor',
        code: 'AR-B002',
        relationship: GenealogyRelationship.child,
        parentIds: ['mother'],
      );
      const photo = 'https://photos.example.invalid/repeated-relative';
      final repeatedMember = initiator == 'mother' ? child : mother;
      when(
        () => repository.findAnimal('sibling', repeatedMember.code!),
      ).thenAnswer(
        (_) async => GenealogyCandidate(
          species: 'CAT',
          id: repeatedMember.relativeAnimalId!,
          code: repeatedMember.code!,
          name: repeatedMember.name,
          sameOwner: false,
          profilePictureUrl: photo,
        ),
      );
      final branches = [
        const PersistentGenealogyBranch(
          id: 'birth',
          root: mother,
          children: [
            child,
            GenealogyRelative(
              id: 'sibling',
              relativeAnimalId: 'sibling',
              name: 'Hermana',
              relationship: GenealogyRelationship.child,
            ),
          ],
          revision: '1',
        ),
        PersistentGenealogyBranch(
          id: 'union',
          root: child,
          partner: mother,
          partnerInitiatorAnimalId: initiator,
          children: const [
            GenealogyRelative(
              id: 'offspring',
              relativeAnimalId: 'offspring',
              name: 'Descendiente',
              relationship: GenealogyRelationship.child,
              parentIds: ['root', 'mother'],
            ),
          ],
          revision: '1',
        ),
      ];
      Offset position(String name) {
        final circle = find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == name,
        );
        final repeated =
            initiator == 'mother' && name == 'Thor' ||
            initiator != 'mother' && name == 'Vaca';
        expect(circle, findsNWidgets(repeated ? 2 : 1));
        return tester.getCenter(circle.first);
      }

      Offset? expected;
      for (final (id, name) in [
        ('root', 'Thor'),
        ('mother', 'Vaca'),
        ('sibling', 'Hermana'),
      ]) {
        when(() => repository.tree(id)).thenAnswer((_) async => []);
        when(
          () => repository.familyBranches(id),
        ).thenAnswer((_) async => branches);
        await tester.pumpWidget(const SizedBox.shrink());
        await openTree(
          tester,
          repository,
          animal: AnimalModel(
            id: id,
            name: name,
            code: 'AR-B034',
            family: 'Bovino',
            species: 'CATTLE',
          ),
        );
        final difference = position('Thor') - position('Vaca');
        expect(difference.dy, 156);
        expected ??= difference;
        expect(difference, expected);
        expect(position('Hermana').dy, position('Thor').dy);
        final duplicateName = initiator == 'mother' ? 'Thor' : 'Vaca';
        final duplicate = tester.getCenter(
          find
              .byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    widget.properties.label == duplicateName,
              )
              .last,
        );
        expect(
          duplicate.dx,
          greaterThan(position(initiator == 'mother' ? 'Vaca' : 'Thor').dx),
        );
        if (initiator != 'mother') expect(duplicate.dy, position('Thor').dy);
        expect(position('Descendiente').dy, greaterThan(position('Thor').dy));
        if (id == 'sibling') {
          final appearances = find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.label == duplicateName,
          );
          for (final appearance in [appearances.first, appearances.last]) {
            expect(
              find.descendant(
                of: appearance,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Image &&
                      widget.image is NetworkImage &&
                      (widget.image as NetworkImage).url == photo,
                ),
              ),
              findsOneWidget,
            );
          }
          verify(
            () => repository.findAnimal('sibling', repeatedMember.code!),
          ).called(inInclusiveRange(1, 2));
          final reference = configuredTooltip('Mismo animal');
          expect(reference, findsOneWidget);
          await tester.ensureVisible(reference);
          final mouse = await tester.createGesture(
            kind: ui.PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: tester.getCenter(reference));
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Mismo animal'), findsNothing);
          await mouse.removePointer();
          final matchBorders = find.descendant(
            of: appearances,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.position == DecorationPosition.foreground &&
                  widget.decoration is ShapeDecoration &&
                  (widget.decoration as ShapeDecoration).shape is CircleBorder,
            ),
          );
          Iterable<int> borderAlpha() => tester
              .widgetList<DecoratedBox>(matchBorders)
              .map(
                (widget) =>
                    (((widget.decoration as ShapeDecoration).shape
                                    as CircleBorder)
                                .side
                                .color
                                .a *
                            255)
                        .round(),
              );
          expect(borderAlpha(), [0, 0]);
          final badge = tester.getRect(reference);
          final outsideCircle = Offset(badge.left + 4, badge.center.dy);
          expect(
            tester.getRect(appearances.last).contains(outsideCircle),
            isFalse,
          );
          await tester.tapAt(outsideCircle);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 110));
          expect(borderAlpha(), everyElement(inInclusiveRange(1, 254)));
          await tester.pump(const Duration(milliseconds: 110));
          expect(borderAlpha(), [255, 255]);
          await tester.pump(const Duration(seconds: 2));
          expect(borderAlpha(), [255, 255]);
          await tester.pump(const Duration(milliseconds: 180));
          await tester.pump(const Duration(milliseconds: 110));
          expect(borderAlpha(), everyElement(inInclusiveRange(1, 254)));
          await tester.pump(const Duration(milliseconds: 110));
          expect(borderAlpha(), [0, 0]);
        }
        if (name == duplicateName) {
          final selected = find.byWidgetPredicate(
            (widget) => widget is Semantics && widget.properties.label == name,
          );
          final outlines = find.descendant(
            of: selected,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Material &&
                  widget.shape is CircleBorder &&
                  (widget.shape! as CircleBorder).side.width == 4,
            ),
          );
          expect(outlines, findsNWidgets(2));
        }
        expect(
          configuredTooltip(
            initiator == 'mother'
                ? 'Agregar cría de Vaca y Thor'
                : 'Agregar cría de Thor y Vaca',
          ),
          id == 'sibling' ? findsNothing : findsOneWidget,
        );
        if (initiator == 'root' && id == 'root') {
          when(
            () => repository.removeBranchMember(
              'root',
              'birth',
              'mother',
              GenealogyRelationship.parent,
              any(),
            ),
          ).thenAnswer((_) async {});
          final parentOptions = configuredTooltip('Opciones de Vaca').first;
          await tester.ensureVisible(parentOptions);
          await tester.tap(parentOptions);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pumpAndSettle();
          verify(
            () => repository.removeBranchMember(
              'root',
              'birth',
              'mother',
              GenealogyRelationship.parent,
              any(),
            ),
          ).called(1);
          verifyNever(
            () => repository.removeBranchMember(
              'root',
              'union',
              'mother',
              GenealogyRelationship.partner,
              any(),
            ),
          );
          clearInteractions(repository);
        }
        if (initiator != null && id == 'root') {
          when(
            () => repository.removeBranchMember(
              'root',
              'union',
              'mother',
              GenealogyRelationship.partner,
              any(),
            ),
          ).thenAnswer((_) async {});
          final options = configuredTooltip('Opciones de $duplicateName').last;
          await tester.ensureVisible(options);
          expect(
            tester.state<TooltipState>(options).ensureTooltipVisible(),
            isFalse,
          );
          await tester.tap(options);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Eliminar'));
          await tester.pumpAndSettle();
          verify(
            () => repository.removeBranchMember(
              'root',
              'union',
              'mother',
              GenealogyRelationship.partner,
              any(),
            ),
          ).called(1);
          verifyNever(
            () => repository.removeBranchMember(
              'root',
              'birth',
              any(),
              GenealogyRelationship.parent,
              any(),
            ),
          );
        }
      }
      if (initiator != 'root') {
        when(() => repository.familyBranches('root')).thenAnswer(
          (_) async => [
            PersistentGenealogyBranch(
              id: 'birth',
              root: mother,
              children: [branches.first.children.last],
              revision: '2',
            ),
            branches.last,
          ],
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await openTree(tester, repository);
        final calf = find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == 'Thor',
        );
        final cow = find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == 'Vaca',
        );
        expect(calf, findsOneWidget);
        expect(cow, findsOneWidget);
        expect(
          tester.getCenter(calf).dx,
          greaterThan(tester.getCenter(cow).dx),
        );
      }
    });
  }

  testWidgets('keeps the same family layout when highlighting each animal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'genealogy.parentSlots.tutor.root': ['father', 'mother'],
    });
    di.sl.registerSingleton(await SharedPreferences.getInstance());
    addTearDown(() => di.sl.unregister<SharedPreferences>());
    final repository = _Repository();
    const father = GenealogyRelative(
      id: 'father',
      relativeAnimalId: 'father',
      name: 'Silvestre',
      relationship: GenealogyRelationship.father,
    );
    const mother = GenealogyRelative(
      id: 'mother',
      relativeAnimalId: 'mother',
      name: 'Athena',
      relationship: GenealogyRelationship.mother,
    );
    const branch = PersistentGenealogyBranch(
      id: 'family',
      root: mother,
      partner: father,
      revision: '1',
      children: [
        GenealogyRelative(
          id: 'root',
          relativeAnimalId: 'root',
          name: 'Thor',
          relationship: GenealogyRelationship.child,
          parentIds: ['father', 'mother'],
        ),
        GenealogyRelative(
          id: 'sibling',
          relativeAnimalId: 'sibling',
          name: 'Pelos',
          relationship: GenealogyRelationship.child,
          parentIds: ['father', 'mother'],
        ),
        GenealogyRelative(
          id: 'second-sibling',
          relativeAnimalId: 'second-sibling',
          name: 'Milu',
          relationship: GenealogyRelationship.child,
        ),
      ],
    );
    const secondFamily = PersistentGenealogyBranch(
      id: 'second-family',
      root: mother,
      partner: GenealogyRelative(
        id: 'second-partner',
        relativeAnimalId: 'second-partner',
        name: 'Segunda pareja',
        relationship: GenealogyRelationship.partner,
      ),
      children: [],
      revision: '1',
    );
    const childFamily = PersistentGenealogyBranch(
      id: 'child-family',
      root: GenealogyRelative(
        id: 'second-sibling',
        relativeAnimalId: 'second-sibling',
        name: 'Milu',
        relationship: GenealogyRelationship.child,
      ),
      partner: GenealogyRelative(
        id: 'child-partner',
        relativeAnimalId: 'child-partner',
        name: 'Pareja de Milu',
        relationship: GenealogyRelationship.partner,
      ),
      children: [],
      revision: '1',
    );
    void stubChildFamily(String viewer, {List<String> via = const []}) {
      when(
        () => repository.connected(viewer, 'second-sibling', via: via),
      ).thenAnswer(
        (_) async =>
            (relatives: <GenealogyRelative>[], branches: [childFamily]),
      );
    }

    stubChildFamily('root');
    when(
      () => repository.tree('root'),
    ).thenAnswer((_) async => [father, mother]);
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => [branch]);
    for (final parent in ['father', 'mother']) {
      when(() => repository.connected('root', parent)).thenAnswer(
        (_) async => (
          relatives: <GenealogyRelative>[],
          branches: [branch, if (parent == 'mother') secondFamily],
        ),
      );
    }

    final connectedMother = Completer<ConnectedGenealogy>();
    var connectedReadStarted = false;
    when(() => repository.connected('root', 'mother')).thenAnswer((_) {
      connectedReadStarted = true;
      return connectedMother.future;
    });
    Finder circle(String name) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == name,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(380, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: AnimalGenealogyScreen(animal: _animal, repository: repository),
      ),
    );
    for (var frame = 0; frame < 10 && !connectedReadStarted; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(connectedReadStarted, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(circle('Thor'), findsNothing);

    connectedMother.complete((
      relatives: <GenealogyRelative>[],
      branches: [branch, secondFamily],
    ));
    await tester.pumpAndSettle();
    expect(circle('Thor'), findsOneWidget);
    expect(circle('Pelos'), findsOneWidget);
    expect(circle('Milu'), findsOneWidget);
    final siblings = [
      tester.getCenter(circle('Pelos')),
      tester.getCenter(circle('Milu')),
      tester.getCenter(circle('Thor')),
    ]..sort((a, b) => a.dx.compareTo(b.dx));
    expect(siblings.map((sibling) => sibling.dy).toSet(), hasLength(1));
    expect(siblings[1].dx - siblings[0].dx, 106);
    final milu = tester.getCenter(circle('Milu'));
    final miluPartner = tester.getCenter(circle('Pareja de Milu'));
    expect(miluPartner.dy, milu.dy);
    expect(miluPartner.dx, greaterThan(milu.dx));
    expect(siblings[2].dx - miluPartner.dx, 106);
    final silvestre = tester.getCenter(circle('Silvestre'));
    expect(tester.getCenter(circle('Athena')).dx, lessThan(silvestre.dx));
    final secondPartner = tester.getCenter(circle('Segunda pareja'));
    expect(secondPartner.dx, silvestre.dx);
    expect(secondPartner.dy, greaterThan(siblings.first.dy));
    const names = [
      'Athena',
      'Silvestre',
      'Thor',
      'Pelos',
      'Milu',
      'Segunda pareja',
      'Pareja de Milu',
    ];
    List<Offset> positions() {
      final origin = tester.getCenter(circle('Athena'));
      return [
        for (final name in names) tester.getCenter(circle(name)) - origin,
      ];
    }

    List<(Offset, Offset)> links() {
      final diagram = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      return (diagram.painter as dynamic).lines as List<(Offset, Offset)>;
    }

    String activeNode() =>
        (tester.widget(
                      find.byWidgetPredicate(
                        (widget) =>
                            widget.runtimeType.toString() ==
                                '_GenealogyCircle' &&
                            (widget as dynamic).root == true,
                      ),
                    )
                    as dynamic)
                .label
            as String;
    final expected = positions();
    final expectedLinks = links();
    expect(activeNode(), 'Thor');
    for (final (id, name, branches) in [
      ('mother', 'Athena', [branch, secondFamily]),
      ('father', 'Silvestre', [branch]),
      ('second-partner', 'Segunda pareja', [secondFamily]),
      ('sibling', 'Pelos', [branch]),
      ('root', 'Thor', [branch]),
    ]) {
      when(() => repository.tree(id)).thenAnswer((_) async => []);
      when(
        () => repository.familyBranches(id),
      ).thenAnswer((_) async => branches);
      when(() => repository.connected(id, 'mother')).thenAnswer(
        (_) async => (
          relatives: <GenealogyRelative>[],
          branches: [branch, secondFamily],
        ),
      );
      stubChildFamily(id, via: id == 'second-partner' ? ['mother'] : const []);
      await openTree(
        tester,
        repository,
        animal: AnimalModel(
          id: id,
          name: name,
          code: 'AR-F010',
          family: 'Felino',
          species: 'CAT',
        ),
      );
      expect(positions(), expected);
      expect(links(), expectedLinks);
      expect(activeNode(), name);
    }
    final before =
        tester.getCenter(circle('Milu')) - tester.getCenter(circle('Thor'));
    await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pareja'));
    await tester.pumpAndSettle();
    final active = tester.getCenter(circle('Thor'));
    final after = tester.getCenter(circle('Milu')) - active;
    expect(after.dy, before.dy);
    expect(after.dx, greaterThan(before.dx));
    expect(
      tester.getCenter(circle('Pareja 1')).dx,
      lessThan(active.dx + after.dx),
    );
    when(() => repository.familyBranches('root')).thenAnswer(
      (_) async => [
        branch,
        PersistentGenealogyBranch(
          id: 'pending-union',
          root: branch.children.first,
          pendingPartner: const GenealogyRelative(
            id: 'request',
            name: 'Pareja pendiente',
            relationship: GenealogyRelationship.partner,
            pending: true,
          ),
          children: const [],
          revision: '1',
        ),
      ],
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await openTree(tester, repository);
    expect(circle('Pareja pendiente'), findsOneWidget);
    expect(
      tester.getCenter(circle('Milu')) - tester.getCenter(circle('Thor')),
      after,
    );
  });

  testWidgets('adding a child partner moves the adjacent family right', (
    tester,
  ) async {
    final repository = _Repository();
    const father = GenealogyRelative(
      id: 'father',
      relativeAnimalId: 'father',
      name: 'Padre',
      relationship: GenealogyRelationship.father,
    );
    const mother = GenealogyRelative(
      id: 'mother',
      relativeAnimalId: 'mother',
      name: 'Madre',
      relationship: GenealogyRelationship.mother,
    );
    const other = GenealogyRelative(
      id: 'other',
      relativeAnimalId: 'other',
      name: 'Otra pareja',
      relationship: GenealogyRelationship.partner,
    );
    const sibling = GenealogyRelative(
      id: 'sibling',
      relativeAnimalId: 'sibling',
      name: 'Otra cría',
      relationship: GenealogyRelationship.child,
      parentIds: ['father', 'other'],
    );
    const family = PersistentGenealogyBranch(
      id: 'family',
      root: mother,
      partner: father,
      revision: '1',
      children: [
        GenealogyRelative(
          id: 'root',
          relativeAnimalId: 'root',
          name: 'Thor',
          relationship: GenealogyRelationship.child,
          parentIds: ['father', 'mother'],
        ),
      ],
    );
    const adjacent = PersistentGenealogyBranch(
      id: 'adjacent',
      root: other,
      partner: father,
      children: [sibling],
      revision: '1',
    );
    when(
      () => repository.tree('root'),
    ).thenAnswer((_) async => [mother, father]);
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => [family]);
    when(() => repository.connected('root', 'father')).thenAnswer(
      (_) async =>
          (relatives: <GenealogyRelative>[], branches: [family, adjacent]),
    );
    await openTree(tester, repository);
    Finder circle(String name) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == name,
    );
    Offset relativePosition(String name) =>
        tester.getCenter(circle(name)) - tester.getCenter(circle('Thor'));
    final originalParent = relativePosition('Padre');
    final originalPartner = relativePosition('Otra pareja');
    final originalChild = relativePosition('Otra cría');
    await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pareja'));
    await tester.pumpAndSettle();
    expect(relativePosition('Padre'), originalParent);
    expect(relativePosition('Otra pareja').dy, originalPartner.dy);
    expect(relativePosition('Otra cría').dy, originalChild.dy);
    expect(relativePosition('Otra cría').dx, greaterThan(originalChild.dx));
    expect(relativePosition('Pareja 1').dy, 0);
    expect(
      relativePosition('Otra cría').dx,
      greaterThan(relativePosition('Pareja 1').dx + 84),
    );
  });

  testWidgets('a child draft reserves room before the next family trunk', (
    tester,
  ) async {
    final repository = _Repository();
    const father = GenealogyRelative(
      id: 'father',
      relativeAnimalId: 'father',
      name: 'Padre',
      relationship: GenealogyRelationship.father,
    );
    const mother = GenealogyRelative(
      id: 'mother',
      relativeAnimalId: 'mother',
      name: 'Madre',
      relationship: GenealogyRelationship.mother,
    );
    const other = GenealogyRelative(
      id: 'other',
      relativeAnimalId: 'other',
      name: 'Otra pareja',
      relationship: GenealogyRelationship.partner,
    );
    const family = PersistentGenealogyBranch(
      id: 'family',
      root: father,
      partner: mother,
      partnerInitiatorAnimalId: 'father',
      revision: '1',
      children: [
        GenealogyRelative(
          id: 'root',
          relativeAnimalId: 'root',
          name: 'Thor',
          relationship: GenealogyRelationship.child,
        ),
      ],
    );
    const adjacent = PersistentGenealogyBranch(
      id: 'adjacent',
      root: father,
      partner: other,
      partnerInitiatorAnimalId: 'father',
      children: [],
      revision: '1',
    );
    when(
      () => repository.tree('root'),
    ).thenAnswer((_) async => [father, mother]);
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => [family]);
    when(() => repository.connected('root', 'father')).thenAnswer(
      (_) async =>
          (relatives: <GenealogyRelative>[], branches: [family, adjacent]),
    );
    await openTree(tester, repository);
    Offset center(String name) => tester.getCenter(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      ),
    );
    final originalWidth = center('Otra pareja').dx - center('Padre').dx;
    await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cría'));
    await tester.pumpAndSettle();
    expect(
      center('Otra pareja').dx - center('Padre').dx,
      greaterThan(originalWidth),
    );
    // Keep labels clear of both trunks without doubling the family width.
    expect(center('Thor').dx - center('Padre').dx, greaterThanOrEqualTo(56));
    expect(
      center('Otra pareja').dx - center('Pareja 1').dx,
      greaterThanOrEqualTo(56),
    );
    expect(center('Otra pareja').dx - center('Padre').dx, lessThan(300));
    expect(find.text('Cría 1'), findsOneWidget);
    expect(find.text('Pareja 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draws authorized relatives automatically in the same tree', (
    tester,
  ) async {
    final repository = _Repository();
    final family = _FamilyFixture(repository)..id = 'persistent-branch';
    const kiara = GenealogyRelative(
      id: 'kiara',
      relativeAnimalId: 'kiara',
      name: 'Kiara',
      relationship: GenealogyRelationship.partner,
    );
    family.partner = kiara;
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    const thor = GenealogyRelative(
      id: 'thor-link',
      relativeAnimalId: 'root',
      name: 'Thor',
      relationship: GenealogyRelationship.partner,
    );
    const parent = GenealogyRelative(
      id: 'parent-link',
      relativeAnimalId: 'madera',
      name: 'Madera',
      relationship: GenealogyRelationship.father,
    );
    const sol = GenealogyRelative(
      id: 'sol-link',
      relativeAnimalId: 'sol',
      name: 'Sol',
      relationship: GenealogyRelationship.partner,
    );
    const mango = GenealogyRelative(
      id: 'mango-link',
      relativeAnimalId: 'mango',
      name: 'Mango',
      relationship: GenealogyRelationship.child,
      parentIds: ['kiara', 'sol'],
    );
    var grandchildren = ['Nieta inicial'];
    when(
      () => repository.connected('root', 'mango', via: ['kiara']),
    ).thenAnswer(
      (_) async => (
        relatives: <GenealogyRelative>[],
        branches: [
          PersistentGenealogyBranch(
            id: 'mango-family',
            root: mango,
            revision: '1',
            children: [
              for (final name in grandchildren)
                GenealogyRelative(
                  id: name,
                  name: name,
                  isManual: true,
                  relationship: GenealogyRelationship.child,
                  parentIds: const ['mango'],
                  treeAnimalId: 'mango',
                  familyBranchId: 'mango-family',
                  readOnly: true,
                ),
            ],
          ),
        ],
      ),
    );
    when(() => repository.connected('root', 'kiara')).thenAnswer(
      (_) async => (
        relatives: [thor, parent],
        branches: [
          PersistentGenealogyBranch(
            id: 'kiara-family',
            root: kiara,
            partner: sol,
            children: [mango],
            revision: '1',
          ),
        ],
      ),
    );
    await openTree(tester, repository);
    verify(() => repository.connected('root', 'kiara')).called(1);
    verifyNever(() => repository.tree('kiara'));
    expect(find.text('Genealogía'), findsOneWidget);
    expect(find.text('Familia de Kiara'), findsNothing);
    Finder circle(String name) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == name,
    );
    expect(circle('Thor'), findsOneWidget);
    expect(circle('Kiara'), findsOneWidget);
    expect(circle('Madera'), findsOneWidget);
    final main = tester.getCenter(circle('Thor'));
    final related = tester.getCenter(circle('Kiara'));
    final relatedParent = tester.getCenter(circle('Madera'));
    final relatedPartner = tester.getCenter(circle('Sol'));
    final relatedChild = tester.getCenter(circle('Mango'));
    expect(relatedParent.dy, related.dy - 156);
    expect(relatedPartner.dy, related.dy);
    expect(relatedPartner.dx - related.dx, related.dx - main.dx);
    expect(relatedChild.dx, (related.dx + relatedPartner.dx) / 2);
    expect(relatedChild.dy, related.dy + 156);
    final diagram = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter?.runtimeType.toString() == '_GenealogyLines',
    );
    expect(diagram, findsOneWidget);
    final dynamic painter = tester.widget<CustomPaint>(diagram).painter;
    final lines = painter.lines as List<(Offset, Offset)>;
    final offset =
        tester.getTopLeft(diagram) +
        Offset(painter.horizontalOffset, painter.verticalOffset);
    expect(
      lines.any(
        (line) => line.$1 + offset == tester.getCenter(circle('Kiara')),
      ),
      isTrue,
    );
    final junction = (related + relatedPartner) / 2;
    expect(
      lines.any(
        (line) =>
            line.$1 + offset == junction &&
            line.$2.dx + offset.dx == junction.dx,
      ),
      isTrue,
    );
    expect(configuredTooltip('Agregar parentesco de Kiara'), findsNothing);
    expect(find.text('Ver árbol familiar'), findsNothing);
    expect(circle('Nieta inicial'), findsOneWidget);
    when(
      () => repository.manualDetails(
        'root',
        'Nieta inicial',
        familyBranchId: 'mango-family',
        connectedAnimalId: 'mango',
        via: ['kiara'],
      ),
    ).thenAnswer(
      (_) async => (
        relative: const GenealogyRelative(
          id: 'Nieta inicial',
          name: 'Nieta inicial',
          isManual: true,
          relationship: GenealogyRelationship.child,
          readOnly: true,
          treeAnimalId: 'mango',
          familyBranchId: 'mango-family',
          tutorName: 'Tutora de Mango',
          sex: 'FEMALE',
        ),
        photoValidity: null,
      ),
    );
    await tester.ensureVisible(circle('Nieta inicial'));
    await tester.tap(circle('Nieta inicial'));
    await tester.pumpAndSettle();
    expect(find.text('Tutora de Mango'), findsOneWidget);
    expect(find.text('Hembra'), findsOneWidget);
    expect(find.text('Guardar cambios'), findsNothing);
    Navigator.of(tester.element(find.text('Tutora de Mango'))).pop();
    await tester.pumpAndSettle();
    grandchildren = ['Nieta inicial', 'Nieto agregado'];
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    await refresh;
    expect(circle('Nieta inicial'), findsOneWidget);
    expect(circle('Nieto agregado'), findsOneWidget);
  });

  testWidgets('filling the blue slot keeps the original child line centered', (
    tester,
  ) async {
    final repository = _Repository();
    final family = _FamilyFixture(repository)..id = 'persistent-branch';
    family.children.add(
      const GenealogyRelative(
        id: 'mango',
        name: 'Mango',
        isManual: true,
        relationship: GenealogyRelationship.child,
        parentIds: ['root'],
      ),
    );
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    var state = 0;
    const partner = GenealogyRelative(
      id: 'luna',
      relativeAnimalId: 'luna',
      name: 'Luna',
      relationship: GenealogyRelationship.partner,
    );
    when(() => repository.familyBranches('root')).thenAnswer(
      (_) async => [
        PersistentGenealogyBranch(
          id: family.id!,
          root: family.branch.root,
          children: family.children,
          partner: state == 2 ? partner : null,
          pendingPartner: state == 1
              ? const GenealogyRelative(
                  id: 'request',
                  relativeAnimalId: 'luna',
                  name: 'Luna',
                  relationship: GenealogyRelationship.partner,
                  pending: true,
                )
              : null,
          revision: '$state',
        ),
      ],
    );
    List<(Offset, Offset)> childStrokes() {
      final drawing = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      final dynamic painter = drawing.painter;
      final lines = painter.lines as List<(Offset, Offset)>;
      final pendingLines = painter.pendingLines as List<(Offset, Offset)>;
      final couple = lines.first;
      expect(pendingLines, hasLength(state == 1 ? 1 : 0));
      final end = pendingLines.isEmpty ? couple.$2 : pendingLines.single.$2;
      final middle = (couple.$1 + end) / 2;
      if (state == 1) {
        expect(couple.$2, middle);
        expect(pendingLines.single.$1, middle);
      }
      final child = lines.skip(1).toList();
      expect(child.first.$1, middle);
      return child;
    }

    await openTree(tester, repository);
    final original = childStrokes();
    for (state = 1; state <= 2; state++) {
      await tester.pumpWidget(const SizedBox.shrink());
      await openTree(tester, repository);
      expect(childStrokes(), original);
    }
  });

  testWidgets(
    'an open replacement slot and a writable reservation keep the same child branch',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository)..id = 'persistent-branch';
      family.children.add(
        const GenealogyRelative(
          id: 'mango',
          name: 'Mango',
          isManual: true,
          relationship: GenealogyRelationship.child,
          parentIds: ['root', 'former'],
        ),
      );
      when(() => repository.tree('root')).thenAnswer((_) async => []);
      var reserved = false;
      when(() => repository.familyBranches('root')).thenAnswer(
        (_) async => [
          PersistentGenealogyBranch(
            id: family.id!,
            root: family.branch.root,
            children: List.of(family.children),
            revision: '2',
            pendingPartner: reserved
                ? const GenealogyRelative(
                    id: 'request',
                    relativeAnimalId: 'luna',
                    name: 'Luna',
                    relationship: GenealogyRelationship.partner,
                    pending: true,
                  )
                : null,
            allowsChildWrites: reserved,
          ),
        ],
      );
      await openTree(tester, repository);
      await tester.tap(find.text('Pareja 1'));
      await tester.pumpAndSettle();
      expect(find.text('Agregar detalles'), findsOneWidget);
      expect(find.text('Buscar ID'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      reserved = true;
      await openTree(tester, repository);
      await tester.tap(configuredTooltip('Agregar cría de Pareja 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar detalles'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Brisa');
      tester
          .widget<CustomDateField>(find.byType(CustomDateField).first)
          .onChanged!(DateTime(2020));
      await tester.pump();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      verify(
        () => repository.addBranchMember(
          'root',
          'persistent-branch',
          any(),
          any(),
          partner: false,
        ),
      ).called(1);
      expect(find.text('Brisa'), findsOneWidget);
      expect(find.text('Mango'), findsOneWidget);
    },
  );

  testWidgets(
    'a child request by ID draws a pending line in its family branch',
    (tester) async {
      final repository = _Repository();
      final family = _FamilyFixture(repository)..id = 'persistent-branch';
      family.partner = const GenealogyRelative(
        id: 'partner',
        relativeAnimalId: 'partner',
        name: 'Luna',
        relationship: GenealogyRelationship.partner,
      );
      when(() => repository.tree('root')).thenAnswer(
        (_) async => const [
          GenealogyRelative(
            id: 'request',
            relativeAnimalId: 'child',
            name: 'Mango',
            relationship: GenealogyRelationship.child,
            familyBranchId: 'persistent-branch',
            pending: true,
          ),
        ],
      );
      await openTree(tester, repository);
      expect(
        find.descendant(
          of: find
              .ancestor(of: find.text('Mango'), matching: find.byType(Column))
              .first,
          matching: find.text('Confirmación pendiente'),
        ),
        findsOneWidget,
      );
      final drawing = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter?.runtimeType.toString() == '_GenealogyLines',
        ),
      );
      final dynamic painter = drawing.painter;
      final strokes = painter.pendingLines as List<(Offset, Offset)>;
      expect(strokes, hasLength(3));
      expect(strokes.first.$1.dy, lessThan(strokes.last.$2.dy));
      expect(strokes.last.$1.dx, strokes.last.$2.dx);
    },
  );

  testWidgets('parent placeholders do not offer to add a child', (
    tester,
  ) async {
    final repository = _Repository();
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    await openTree(tester, repository);
    await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progenitores'));
    await tester.pumpAndSettle();
    expect(
      configuredTooltip('Agregar cría de los progenitores de Thor'),
      findsNothing,
    );
  });

  for (final (owned, pending) in [
    (false, false),
    (true, true),
    (true, false),
  ]) {
    testWidgets(
      'parent junction requires a confirmed owned parent (owned: $owned, pending: $pending)',
      (tester) async {
        final repository = _Repository();
        when(() => repository.tree('root')).thenAnswer(
          (_) async => [
            GenealogyRelative(
              id: 'registered',
              relativeAnimalId: 'father',
              name: 'Milo',
              code: 'AR-F010',
              relationship: GenealogyRelationship.father,
              pending: pending,
            ),
            const GenealogyRelative(
              id: 'manual',
              name: 'Luna',
              relationship: GenealogyRelationship.mother,
              isManual: true,
            ),
          ],
        );
        when(() => repository.findAnimal('root', 'AR-F010')).thenAnswer(
          (_) async => GenealogyCandidate(
            species: 'CAT',
            id: 'father',
            name: 'Milo',
            code: 'AR-F010',
            sameOwner: owned,
          ),
        );
        await openTree(tester, repository);
        final junction = configuredTooltip(
          'Agregar cría de los progenitores de Thor',
        );
        if (!owned || pending) {
          expect(junction, findsNothing);
          return;
        }
        await tester.tap(junction);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agregar detalles'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<GenealogyRelativeForm>(find.byType(GenealogyRelativeForm))
              .relationship,
          GenealogyRelationship.sibling,
        );
      },
    );
  }

  testWidgets('adding a child keeps the shared tree and opens both slots', (
    tester,
  ) async {
    final repository = _Repository();
    final family = _FamilyFixture(repository)..id = 'family';
    family.children.add(
      const GenealogyRelative(
        id: 'mango',
        name: 'Mango',
        relationship: GenealogyRelationship.child,
        isManual: true,
      ),
    );
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => [family.branch]);
    await openTree(tester, repository);
    Offset center(String name) => tester.getCenter(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      ),
    );
    final separation = center('Mango') - center('Thor');
    await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cría'));
    await tester.pumpAndSettle();
    expect(center('Mango') - center('Thor'), separation);
    expect(find.text('Pareja 2'), findsOneWidget);
    expect(find.text('Cría 1'), findsOneWidget);
    await tester.tap(find.text('Cría 1'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Agregar detalles'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Buscar ID'), findsOneWidget);
  });

  testWidgets('new partners stay below existing partners after reopening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    di.sl.registerSingleton(await SharedPreferences.getInstance());
    addTearDown(() => di.sl.unregister<SharedPreferences>());
    final repository = _Repository();
    const animal = AnimalModel(
      id: 'root',
      name: 'Thor',
      code: 'AR-F001',
      family: 'Felino',
      species: 'CAT',
      ownerId: 'tutor',
    );
    PersistentGenealogyBranch branch(String id, String name) =>
        PersistentGenealogyBranch(
          id: id,
          root: const GenealogyRelative(
            id: 'root',
            name: 'Thor',
            relationship: GenealogyRelationship.partner,
          ),
          partner: GenealogyRelative(
            id: id,
            name: name,
            relationship: GenealogyRelationship.partner,
            isManual: true,
          ),
          children: const [],
          revision: '1',
        );
    final branches = [branch('first', 'Luna')];
    when(() => repository.tree('root')).thenAnswer((_) async => []);
    when(
      () => repository.familyBranches('root'),
    ).thenAnswer((_) async => [...branches]);
    await openTree(tester, repository, animal: animal);
    Offset center(String name) => tester.getCenter(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      ),
    );
    final first = center('Luna');

    branches.insert(0, branch('second', 'Sol'));
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    await refresh;
    expect(center('Luna'), first);
    final second = center('Sol');
    expect(second.dy, greaterThan(first.dy));

    branches.insert(0, branch('third', 'Mica'));
    await tester.pumpWidget(const SizedBox.shrink());
    await openTree(tester, repository, animal: animal);
    expect(center('Luna'), first);
    expect(center('Sol'), second);
    expect(center('Mica').dy, greaterThan(second.dy));
  });

  testWidgets(
    'stacked partners keep their own branches and a gap above a child name',
    (tester) async {
      final repository = _Repository();
      when(() => repository.tree('root')).thenAnswer(
        (_) async => [
          const GenealogyRelative(
            id: 'pair-1',
            name: 'Luna',
            relationship: GenealogyRelationship.partner,
            isManual: true,
          ),
          const GenealogyRelative(
            id: 'pair-2',
            name: 'Mica',
            relationship: GenealogyRelationship.partner,
          ),
          GenealogyRelative(
            id: 'child-1',
            name: 'Mango',
            anchorId: 'pair-1',
            relationship: GenealogyRelationship.child,
            birthDate: DateTime(2022, 11, 12),
          ),
        ],
      );
      await openTree(tester, repository);
      Finder circle(String name) => find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      );
      final partner1 = tester.getCenter(circle('Luna'));
      final partner2 = tester.getCenter(circle('Mica'));
      final child = tester.getCenter(circle('Mango'));
      final root = tester.getCenter(circle('Thor'));
      expect(partner1.dx, partner2.dx);
      expect(partner1.dx - root.dx, 148);
      expect(child.dy, greaterThan(partner1.dy));
      expect(child.dy, lessThan(partner2.dy));
      expect(configuredTooltip('Agregar cría de Pareja 1'), findsOneWidget);
      expect(configuredTooltip('Agregar cría de Pareja 2'), findsOneWidget);

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('genealogy-preview')),
      );
      await tester.runAsync(() async {
        final frame = await boundary.toImage();
        try {
          final pixels = (await frame.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int pixel(int x, int y) =>
              pixels.getUint32((y * frame.width + x) * 4);
          final centerX = child.dx.round();
          bool hasStroke(int y) => [
            centerX - 1,
            centerX,
            centerX + 1,
          ].any((x) => pixel(x, y) != pixel(centerX + 8, y));
          expect(hasStroke((child.dy - 72).round()), isTrue);
          expect(hasStroke((child.dy - 59).round()), isFalse);
          final trunkX = root.dx.round();
          final nameY = (child.dy - 48).round();
          expect(
            [
              trunkX - 1,
              trunkX,
              trunkX + 1,
            ].any((x) => pixel(x, nameY) != pixel(trunkX + 4, nameY)),
            isTrue,
          );
        } finally {
          frame.dispose();
        }
      });

      await tester.tap(configuredTooltip('Agregar parentesco de Thor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pareja'));
      await tester.pumpAndSettle();
      expect(find.text('Pareja 3'), findsOneWidget);
    },
  );
  testWidgets('partner lines widen together as children are added', (
    tester,
  ) async {
    final repository = _Repository();
    var childCount = 1;
    when(() => repository.tree('root')).thenAnswer(
      (_) async => [
        ...const [
          GenealogyRelative(
            id: 'a',
            name: 'Luna',
            relationship: GenealogyRelationship.partner,
            isManual: true,
          ),
          GenealogyRelative(
            id: 'b',
            name: 'Sol',
            relationship: GenealogyRelationship.partner,
            isManual: true,
          ),
          GenealogyRelative(
            id: 'c',
            name: 'Mica',
            relationship: GenealogyRelationship.partner,
            isManual: true,
          ),
          GenealogyRelative(
            id: 'd',
            name: 'Pino',
            relationship: GenealogyRelationship.child,
            familyPartnerId: 'b',
            isManual: true,
          ),
          GenealogyRelative(
            id: 'e',
            name: 'Mango',
            relationship: GenealogyRelationship.child,
            familyPartnerId: 'c',
            isManual: true,
          ),
        ],
        if (childCount >= 2)
          const GenealogyRelative(
            id: 'f',
            name: 'Nube',
            relationship: GenealogyRelationship.child,
            familyPartnerId: 'c',
            isManual: true,
          ),
        if (childCount == 3)
          const GenealogyRelative(
            id: 'g',
            name: 'Olmo',
            relationship: GenealogyRelationship.child,
            familyPartnerId: 'c',
            isManual: true,
          ),
      ],
    );
    await openTree(tester, repository);
    Offset center(String label) => tester.getCenter(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == label,
      ),
    );
    void expectPartnerLines(double length) {
      final root = center('Thor');
      for (final partner in ['Luna', 'Sol', 'Mica']) {
        expect(center(partner).dx - root.dx, length);
      }
      expect(center('Sol').dy - center('Luna').dy, 112);
      expect(center('Mica').dy - center('Pino').dy, 112);
    }

    expectPartnerLines(148);
    for (childCount = 2; childCount <= 3; childCount++) {
      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      await refresh;
      expectPartnerLines(148 + (childCount - 2) * 106);
      expect(
        center('Pino').dy - center('Sol').dy,
        center('Mango').dy - center('Mica').dy,
      );
      expect(center('Nube').dx - center('Mango').dx, 106);
    }
  });

  testWidgets(
    'each partner has a child action and drafts stay with the active animal',
    (tester) async {
      final repository = _Repository();
      const antonio = AnimalModel(
        id: 'antonio',
        name: 'Antonio',
        code: 'AR-F001',
        family: 'Felino',
        species: 'CAT',
      );
      const pepito = AnimalModel(
        id: 'pepito',
        name: 'Pepito',
        code: 'AR-C001',
        family: 'Canino',
      );
      when(() => repository.tree('antonio')).thenAnswer((_) async => []);
      when(() => repository.tree('pepito')).thenAnswer((_) async => []);
      await openTree(tester, repository, animal: antonio);
      for (var index = 1; index <= 5; index++) {
        final root = configuredTooltip('Agregar parentesco de Antonio');
        await tester.ensureVisible(root);
        await tester.tap(root);
        await tester.pumpAndSettle();
        await tester.tap(find.text(index == 5 ? 'Cría' : 'Pareja'));
        await tester.pumpAndSettle();
      }
      for (var index = 1; index <= 5; index++) {
        final button = configuredTooltip('Agregar cría de Pareja $index');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        final option = find.widgetWithText(ListTile, 'Agregar detalles');
        expect(option, findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Buscar ID'), findsOneWidget);
        Navigator.of(tester.element(option)).pop();
        await tester.pumpAndSettle();
      }
      await openTree(tester, repository, animal: pepito);
      expect(find.textContaining('de Pepito para empezar'), findsOneWidget);
      expect(find.text('Pareja 1'), findsNothing);
      expect(configuredTooltip('Agregar parentesco de Antonio'), findsNothing);
      verify(() => repository.tree('pepito')).called(1);
    },
  );
}
