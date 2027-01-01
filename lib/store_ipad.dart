import 'dart:io';
import 'package:dio/dio.dart';
import 'package:animal_record/features/auth/data/models/user_model.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/core/services/token_storage.dart';
import 'dart:async';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:logger/logger.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:animal_record/features/auth/presentation/pages/login_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/splash_screen.dart';
import 'package:animal_record/features/home/presentation/pages/home_screen.dart';
import 'package:animal_record/features/home/presentation/navigation/home_section_navigation.dart';
import 'package:animal_record/features/home/presentation/navigation/animal_transfer_navigation.dart';
import 'package:animal_record/core/notifications/data/firebase_push_notifications.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/presentation/pages/animal_transfer_notifications_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/transfer_push_coordinator.dart';
import 'package:animal_record/features/home/domain/services/animal_transfer_availability.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/features/auth/domain/usecases/validate_password_token_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/validate_pin_token_usecase.dart';

import 'package:animal_record/features/auth/presentation/pages/profile_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/edit_profile_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/my_account_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/welcome_social_page.dart';

import 'package:animal_record/core/theme/app_theme.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/locations/presentation/cubit/locations_cubit.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';
import 'package:animal_record/features/catalogs/presentation/cubit/catalogs_cubit.dart';
import 'package:animal_record/core/services/deep_link_service.dart';
import 'package:animal_record/features/auth/presentation/pages/reset_password_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/link_expired_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/forgot_password_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/forgot_pin_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/reset_pin_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_detail_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_info_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_clinical_history_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_vaccinations_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_documents_screen.dart';
import 'package:animal_record/features/home/presentation/pages/animal_file_records_screen.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/diary/presentation/pages/animal_diary_screen.dart';
import 'package:animal_record/features/diary/presentation/pages/animal_diary_create_screen.dart';
import 'package:animal_record/features/diary/presentation/cubit/diary_cubit.dart';
import 'package:animal_record/features/diary/domain/entities/diary_entry_entity.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_cubit.dart';
import 'package:animal_record/features/shared_files/presentation/navigation/shared_file_upload_route.dart';
import 'package:animal_record/features/shared_files/presentation/pages/shared_file_analysis_review_screen.dart';
import 'package:animal_record/features/shared_files/domain/entities/shared_file_analysis_entity.dart';
import 'package:animal_record/features/shared_files/presentation/widgets/shared_files_navigation_coordinator.dart';
import 'package:animal_record/features/medical_documents/domain/entities/medical_document_entity.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The shared authentication interceptor logs token fragments. Integration
  // builds disable logger output so transfer proofs and credentials stay private.
  if (AnimalTransferAvailability.integration) Logger.level = Level.off;

  // .env.physical is the frontend production configuration.
  // .env.development is used only by explicit transfer integration builds.
  await dotenv.load(
    fileName: AnimalTransferAvailability.integration
        ? '.env.development'
        : '.env.physical',
  );

  await di.init();
  final owner = <String, dynamic>{
    'id': 'demo-owner',
    'name': 'Valentina',
    'roles': ['PROPIETARIO_MASCOTA'],
    'isVerified': true,
    'authMethod': 'EMAIL',
  };
  final animals = <Map<String, dynamic>>[
    for (final item in [
      ('Bruno', 'CANINE', 'Labrador retriever', 'MALE', 'C001', 27.5),
      ('Luna', 'FELINE', 'Siamés', 'FEMALE', 'F002', 4.2),
      ('Canela', 'BOVINE', 'Jersey', 'FEMALE', 'B003', 410.0),
      ('Relámpago', 'EQUINE', 'Criollo', 'MALE', 'E004', 460.0),
    ])
      {
        'id': item.$5,
        'code': 'AR-${item.$5}',
        'name': item.$1,
        'species': item.$2,
        'breed': item.$3,
        'sex': item.$4,
        'weight': item.$6,
        'ownerId': 'demo-owner',
        'birthdate': '2023-05-20',
        'reproductiveStatus': 'NEUTERED',
        'temperament': ['Sociable', 'Juguetón'],
        'isActive': true,
      },
  ];
  final today = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  final events = <Map<String, dynamic>>[
    for (final e in [
      (0, 0, 'Control veterinario', 14),
      (1, 1, 'Vacunación anual', 16),
      (2, 2, 'Control de peso', 10),
      (4, 3, 'Revisión dental', 9),
    ])
      {
        'id': 'event-${e.$2}',
        'version': 1,
        'allDay': false,
        'name': e.$3,
        'animals': [animals[e.$2]],
        'startsAt': DateTime.utc(
          today.year,
          today.month,
          today.day + e.$1,
          e.$4 + 5,
        ).toIso8601String(),
        'endsAt': DateTime.utc(
          today.year,
          today.month,
          today.day + e.$1,
          e.$4 + 5,
          30,
        ).toIso8601String(),
      },
  ];
  final dio = di.sl<Dio>();
  dio.interceptors.clear();
  dio.options.baseUrl = 'https://demo.invalid';
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (req, h) {
        final path = req.path;
        dynamic body = <String, dynamic>{
          'items': [],
          'total': 0,
          'data': [],
          'unreadCount': 0,
        };
        if (path.startsWith('/users/')) body = owner;
        if (path.startsWith('/animals/owner')) body = animals;
        if (path == '/calendar/events')
          body = <String, dynamic>{'items': events};
        for (final pet in animals) {
          if (path == '/animals/${pet["id"]}') body = pet;
        }
        debugPrint('STORE: $path');
        h.resolve(Response(requestOptions: req, statusCode: 200, data: body));
      },
    ),
  );
  await di.sl<TokenStorage>().saveUserId('demo-owner');
  if (!Platform.isIOS || Platform.environment['STORE_FIXTURE'] != 'yes') {
    throw StateError('Simulator-only fixture');
  }
  runApp(const MyApp());
  final home = Platform.environment['HOME']!;
  final folder = Directory('$home/Documents');
  await folder.create(recursive: true);
  for (final page in ['inicio', 'animales', 'agenda', 'detalle', 'perfil']) {
    final nav = navigatorKey.currentState;
    if (page == 'animales' || page == 'agenda') {
      nav!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => HomeScreen(
            initialSection: page == 'agenda'
                ? homeAgendaSection
                : homeMyAnimalsSection,
          ),
        ),
      );
    }
    if (page == 'detalle' || page == 'perfil') {
      final pets = nav!.context.read<AnimalCubit>().animals;
      if (pets.isEmpty) break;
      nav.pushNamed(
        page == 'detalle' ? AppRoutes.animalDetail : AppRoutes.animalInfo,
        arguments: AnimalModel.fromEntity(pets.first),
      );
    }
    await Future<void>.delayed(Duration(seconds: page == 'inicio' ? 8 : 5));
    await WidgetsBinding.instance.endOfFrame;
    await File('$home/Documents/$page.ready').writeAsString(page);
    for (
      int i = 0;
      i < 100 && !File('$home/Documents/$page.done').existsSync();
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
  await File('$home/Documents/finished').writeAsString('ok');
}

class DismissKeyboardOnTapOutside extends StatelessWidget {
  const DismissKeyboardOnTapOutside({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      EditableTextTapOutsideIntent:
          CallbackAction<EditableTextTapOutsideIntent>(
            onInvoke: (intent) {
              intent.focusNode.unfocus();
              return null;
            },
          ),
    },
    child: child,
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => di.sl<AuthBloc>()
            ..emit(
              AuthSuccess(
                UserModel.fromJson({
                  'id': 'demo-owner',
                  'name': 'Valentina',
                  'roles': ['PROPIETARIO_MASCOTA'],
                  'isVerified': true,
                }),
              ),
            ),
        ),
        BlocProvider(create: (context) => di.sl<LocationsCubit>()),
        BlocProvider(create: (context) => di.sl<AnimalCubit>()),
        BlocProvider(create: (context) => di.sl<CatalogsCubit>()),
        BlocProvider(create: (context) => di.sl<DiaryCubit>()),
        BlocProvider(
          create: (context) => di.sl<SharedFilesCubit>()..initialize(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('es', 'ES')],
        debugShowCheckedModeBanner: false,
        title: 'AnimalRecord',
        theme: AppTheme.lightTheme,
        navigatorKey: navigatorKey,
        builder: (context, child) => SafeArea(
          top: false,
          bottom: false,
          child: DismissKeyboardOnTapOutside(
            child: SharedFilesNavigationCoordinator(
              navigatorKey: navigatorKey,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
        initialRoute: AppRoutes.splash,
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.animalTransfer) {
            return buildAnimalTransferRoute(settings);
          }
          if (settings.name == AppRoutes.sharedFileUpload) {
            return buildSharedFileUploadRoute(settings);
          }
          return null;
        },
        routes: {
          AppRoutes.splash: (context) => const HomeScreen(),
          AppRoutes.login: (context) => const LoginScreen(),
          AppRoutes.home: (context) {
            final arguments = ModalRoute.of(context)?.settings.arguments;
            final initialSection = arguments is Map
                ? arguments[homeInitialSectionArgument] as String?
                : null;
            return TransferPushCoordinator(
              notifications: di.sl<TransferNotificationsCubit>(),
              push: di.sl<PushNotifications>(),
              repository: di.sl<AnimalTransferRepository>(),
              previewCache: di.sl<IncomingTransferPreviewRepository>(),
              child: HomeScreen(
                initialSection: initialSection,
                initialAgendaEventId: arguments is Map
                    ? arguments[homeAgendaEventArgument] as String?
                    : null,
              ),
            );
          },
          AppRoutes.notifications: (context) =>
              AnimalTransferNotificationsScreen(
                repository: di.sl<AnimalTransferRepository>(),
                push: di.sl<PushNotifications>(),
                notifications: di.sl<TransferNotificationsCubit>(),
                previewCache: di.sl<IncomingTransferPreviewRepository>(),
              ),
          AppRoutes.profile: (context) => const ProfileScreen(),
          AppRoutes.editProfile: (context) => const EditProfileScreen(),
          AppRoutes.myAccount: (context) => const MyAccountScreen(),
          AppRoutes.welcomeSocial: (context) => const WelcomeSocialPage(),
          AppRoutes.resetPassword: (context) => const ResetPasswordScreen(),
          AppRoutes.linkExpired: (context) {
            final args =
                ModalRoute.of(context)?.settings.arguments
                    as Map<String, dynamic>?;
            return LinkExpiredScreen(isPinFlow: args?['isPinFlow'] == true);
          },
          AppRoutes.forgotPassword: (context) => const ForgotPasswordScreen(),
          AppRoutes.forgotPin: (context) =>
              const ForgotPinScreen(identifier: ''),
          AppRoutes.resetPin: (context) {
            final args =
                ModalRoute.of(context)?.settings.arguments
                    as Map<String, dynamic>?;
            return ResetPinScreen(
              identifier: args?['identifier'] ?? '',
              token: args?['token'] ?? '',
            );
          },
          AppRoutes.animalDetail: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return AnimalDetailScreen(animal: animal);
          },
          AppRoutes.animalInfo: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return AnimalInfoScreen(animal: animal);
          },
          AppRoutes.animalClinicalHistory: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return BlocProvider(
              create: (_) => di.sl<AnimalMedicalDocumentsCubit>()
                ..load(
                  animal.id,
                  history: animal.isHistorical ? animal.ownershipHistory : null,
                  historical: animal.isHistorical,
                  category: MedicalDocumentCategory.clinicalHistory,
                ),
              child: AnimalClinicalHistoryScreen(animal: animal),
            );
          },
          AppRoutes.animalVaccinations: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return BlocProvider(
              create: (_) => di.sl<AnimalMedicalDocumentsCubit>()
                ..load(
                  animal.id,
                  history: animal.isHistorical ? animal.ownershipHistory : null,
                  historical: animal.isHistorical,
                  category: MedicalDocumentCategory.vaccinationCard,
                ),
              child: AnimalVaccinationsScreen(animal: animal),
            );
          },
          AppRoutes.animalDiary: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return AnimalDiaryScreen(animal: animal);
          },
          AppRoutes.animalDiaryCreate: (context) {
            final args = ModalRoute.of(context)!.settings.arguments;
            AnimalModel animal;
            DiaryEntryEntity? entry;

            if (args is AnimalModel) {
              animal = args;
            } else if (args is Map<String, dynamic>) {
              animal = args['animal'] as AnimalModel;
              entry = args['entry'] as DiaryEntryEntity?;
            } else {
              throw Exception('Invalid arguments for animalDiaryCreate route');
            }

            return AnimalDiaryCreateScreen(animal: animal, entry: entry);
          },
          AppRoutes.sharedFileAnalysisReview: (context) {
            final analysis =
                ModalRoute.of(context)!.settings.arguments
                    as SharedFileAnalysisEntity;
            return SharedFileAnalysisReviewScreen(analysis: analysis);
          },
          AppRoutes.sharedFileSend: (context) {
            final analysis =
                ModalRoute.of(context)!.settings.arguments
                    as SharedFileAnalysisEntity;
            return SharedFileSendScreen(analysis: analysis);
          },
          AppRoutes.animalDocuments: (context) {
            final arguments = ModalRoute.of(context)!.settings.arguments;
            final animalId = arguments is String
                ? arguments
                : (arguments as Map)['animalId'] as String;
            final animal =
                arguments is Map && arguments['animal'] is AnimalModel
                ? arguments['animal'] as AnimalModel
                : null;
            final initialCategory =
                arguments is Map &&
                    arguments['initialCategory'] is MedicalDocumentCategory
                ? arguments['initialCategory'] as MedicalDocumentCategory
                : MedicalDocumentCategory.prescription;
            return BlocProvider(
              create: (_) => di.sl<AnimalMedicalDocumentsCubit>()
                ..load(
                  animalId,
                  history: animal?.isHistorical == true
                      ? animal?.ownershipHistory
                      : null,
                  historical: animal?.isHistorical ?? false,
                  category: initialCategory,
                ),
              child: AnimalDocumentsScreen(
                animalId: animalId,
                animal: animal,
                initialCategory: initialCategory,
              ),
            );
          },
          AppRoutes.animalDiagnosticImages: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return BlocProvider(
              create: (_) => di.sl<AnimalMedicalDocumentsCubit>()
                ..load(
                  animal.id,
                  history: animal.isHistorical ? animal.ownershipHistory : null,
                  historical: animal.isHistorical,
                  category: MedicalDocumentCategory.diagnosticImage,
                ),
              child: AnimalFileRecordsScreen(
                animal: animal,
                section: AnimalFileRecordSection.diagnosticImages,
              ),
            );
          },
          AppRoutes.animalLaboratoryResults: (context) {
            final animal =
                ModalRoute.of(context)!.settings.arguments as AnimalModel;
            return BlocProvider(
              create: (_) => di.sl<AnimalMedicalDocumentsCubit>()
                ..load(
                  animal.id,
                  history: animal.isHistorical ? animal.ownershipHistory : null,
                  historical: animal.isHistorical,
                  category: MedicalDocumentCategory.laboratoryResult,
                ),
              child: AnimalFileRecordsScreen(
                animal: animal,
                section: AnimalFileRecordSection.laboratoryResults,
              ),
            );
          },
        },
      ),
    );
  }
}
