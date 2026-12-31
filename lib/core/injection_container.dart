import 'dart:async';

import 'package:animal_record/features/home/domain/repositories/animal_history_repository.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/features/home/data/repositories/agenda_repository_impl.dart';
import 'package:animal_record/features/home/domain/repositories/agenda_repository.dart';
import 'package:animal_record/features/home/domain/services/animal_write_access.dart';
import 'package:animal_record/features/home/data/services/remote_animal_write_access.dart';
import 'package:animal_record/features/medical_documents/domain/services/medical_document_write_access.dart';
import 'package:animal_record/features/medical_documents/data/services/remote_medical_document_write_access.dart';
import 'package:animal_record/features/home/domain/repositories/historical_animal_photo_store.dart';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';
import 'package:animal_record/features/home/domain/usecases/animal_history_usecases.dart';
import 'package:animal_record/features/home/domain/usecases/load_animal_photo_usecase.dart';
import 'package:animal_record/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:animal_record/features/auth/domain/repositories/auth_repository.dart';
import 'package:animal_record/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:animal_record/features/auth/data/repositories/user_cache_impl.dart';
import 'package:animal_record/features/auth/data/services/callback_session_state_cleaner.dart';
import 'package:animal_record/features/auth/data/services/social_session_service_impl.dart';
import 'package:animal_record/features/auth/domain/repositories/user_cache.dart';
import 'package:animal_record/features/home/data/services/historical_animal_photo_cache.dart';
import 'package:animal_record/features/home/data/services/animal_history_cache.dart';
import 'package:animal_record/features/home/data/services/incoming_transfer_cache.dart';
import 'package:animal_record/features/home/presentation/utils/preload_transfer_picture.dart';
import 'package:animal_record/features/auth/domain/services/session_state_cleaner.dart';
import 'package:animal_record/features/auth/domain/services/social_session_service.dart';
import 'package:animal_record/features/auth/domain/usecases/register_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/login_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/logout_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/logout_session_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/check_auth_status_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/verify_code_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/resend_code_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/check_identification_exists_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/check_availability_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/check_social_auth_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/register_social_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/get_user_profile_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/update_profile_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/change_password_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/save_pin_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/verify_pin_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/change_pin_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/update_biometric_status_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/get_biometric_status_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/forgot_password_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/reset_password_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/validate_password_token_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/forgot_pin_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/reset_pin_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/validate_pin_token_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/confirm_profile_picture_usecase.dart';
import 'package:animal_record/features/auth/domain/usecases/upload_profile_picture_usecase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:animal_record/features/locations/data/datasources/locations_local_datasource.dart';
import 'package:animal_record/core/services/s3_upload_service.dart';
import 'package:animal_record/core/services/file_uploader.dart';
import 'package:animal_record/core/services/media_file_service.dart';
import 'package:animal_record/core/services/media_file_service_impl.dart';
import 'package:animal_record/core/services/app_logger.dart';
import 'package:animal_record/core/services/app_logger_impl.dart';

import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';

import 'package:animal_record/features/locations/data/datasources/locations_remote_datasource.dart';
import 'package:animal_record/features/locations/data/repositories/locations_repository_impl.dart';
import 'package:animal_record/features/locations/domain/repositories/locations_repository.dart';
import 'package:animal_record/features/locations/domain/usecases/get_countries_usecase.dart';
import 'package:animal_record/features/locations/domain/usecases/get_departments_usecase.dart';
import 'package:animal_record/features/locations/domain/usecases/get_cities_usecase.dart';
import 'package:animal_record/features/locations/presentation/cubit/locations_cubit.dart';

import 'package:animal_record/features/home/data/datasources/animal_remote_datasource.dart';
import 'package:animal_record/features/home/data/datasources/animal_transfer_remote_datasource.dart';
import 'package:animal_record/features/home/data/repositories/animal_transfer_repository_impl.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:animal_record/features/home/domain/services/transfer_pending_medical_work.dart';
import 'package:animal_record/features/home/data/services/transfer_pending_medical_work_impl.dart';
import 'package:animal_record/features/home/domain/services/historical_file_save_service.dart';
import 'package:animal_record/features/home/data/services/historical_file_saver.dart';
import 'package:animal_record/features/home/data/repositories/animal_repository_impl.dart';
import 'package:animal_record/features/home/domain/repositories/animal_repository.dart';
import 'package:animal_record/features/home/domain/usecases/create_animal_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/get_animals_by_owner_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/search_animals_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/update_animal_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/confirm_animal_picture_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/delete_animal_picture_usecase.dart';
import 'package:animal_record/features/home/domain/usecases/upload_animal_picture_usecase.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_cubit.dart';

import 'package:animal_record/features/catalogs/data/datasources/catalogs_remote_datasource.dart';
import 'package:animal_record/features/catalogs/data/repositories/catalogs_repository_impl.dart';
import 'package:animal_record/features/catalogs/domain/repositories/catalogs_repository.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_species_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_breeds_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_housing_types_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_animal_purposes_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_temperaments_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_adoption_sources_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_identification_types_usecase.dart';
import 'package:animal_record/features/catalogs/domain/usecases/get_registration_associations_usecase.dart';
import 'package:animal_record/features/catalogs/presentation/cubit/catalogs_cubit.dart';

// — Diary feature —
import 'package:animal_record/features/diary/data/datasources/diary_remote_datasource.dart';
import 'package:animal_record/features/diary/data/repositories/diary_repository_impl.dart';
import 'package:animal_record/features/diary/domain/repositories/diary_repository.dart';
import 'package:animal_record/features/diary/domain/usecases/get_diary_entries_usecase.dart';
import 'package:animal_record/features/diary/domain/usecases/create_diary_entry_usecase.dart';
import 'package:animal_record/features/diary/domain/usecases/update_diary_entry_usecase.dart';
import 'package:animal_record/features/diary/domain/usecases/delete_diary_entry_usecase.dart';
import 'package:animal_record/features/diary/domain/usecases/delete_attachment_usecase.dart';
import 'package:animal_record/features/diary/domain/usecases/upload_diary_attachment_usecase.dart';
import 'package:animal_record/features/diary/presentation/cubit/diary_cubit.dart';
import 'package:animal_record/features/shared_files/data/datasources/shared_files_platform_datasource.dart';
import 'package:animal_record/features/shared_files/data/datasources/shared_file_export_datasource.dart';
import 'package:animal_record/features/shared_files/data/services/shared_file_pdf_builder.dart';
import 'package:animal_record/features/shared_files/data/repositories/shared_files_repository_impl.dart';
import 'package:animal_record/features/shared_files/domain/repositories/shared_files_repository.dart';
import 'package:animal_record/features/shared_files/domain/usecases/get_initial_shared_files_usecase.dart';
import 'package:animal_record/features/shared_files/domain/usecases/observe_shared_files_usecase.dart';
import 'package:animal_record/features/shared_files/domain/usecases/pick_manual_shared_file_usecase.dart';
import 'package:animal_record/features/shared_files/domain/usecases/export_shared_file_analysis_pdf_usecase.dart';
import 'package:animal_record/features/shared_files/data/datasources/manual_file_picker_datasource.dart';
import 'package:animal_record/features/shared_files/presentation/cubit/shared_files_cubit.dart';
import 'package:animal_record/features/medical_documents/data/datasources/medical_documents_remote_datasource.dart';
import 'package:animal_record/features/medical_documents/data/datasources/medical_document_ai_feedback_local_datasource.dart';
import 'package:animal_record/features/medical_documents/data/datasources/pending_medical_document_local_datasource.dart';
import 'package:animal_record/features/medical_documents/data/repositories/medical_documents_repository_impl.dart';
import 'package:animal_record/features/medical_documents/data/services/medical_document_file_loader_impl.dart';
import 'package:animal_record/features/medical_documents/data/services/medical_document_file_saver_impl.dart';
import 'package:animal_record/features/home/data/services/animal_weight_service.dart';
import 'package:animal_record/features/medical_documents/data/services/medical_document_response_logger.dart';
import 'package:animal_record/features/medical_documents/domain/repositories/medical_documents_repository.dart';
import 'package:animal_record/features/medical_documents/domain/services/medical_document_file_loader.dart';
import 'package:animal_record/features/medical_documents/domain/services/medical_document_file_saver.dart';
import 'package:animal_record/features/medical_documents/domain/usecases/medical_document_usecases.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/animal_medical_documents_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_detail_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/cubit/medical_document_flow_cubit.dart';
import 'package:animal_record/features/medical_documents/presentation/services/medical_document_analysis_presenter.dart';

import 'package:animal_record/core/services/token_storage.dart';
import 'package:animal_record/core/services/microsoft_auth_service.dart';
import 'package:animal_record/core/services/apple_auth_service.dart';
import 'package:animal_record/core/network/auth_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logger/logger.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:animal_record/core/network/api_log_interceptor.dart';
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/features/home/data/repositories/animal_genealogy_repository_impl.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/core/notifications/data/firebase_push_notifications.dart';
import 'package:animal_record/core/notifications/data/push_installation_registry.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';

final sl = GetIt.instance;

Future<void> init() async {
  final sharedPreferences = await SharedPreferences.getInstance();
  sl.registerLazySingleton<SharedPreferences>(() => sharedPreferences);

  sl.registerLazySingleton(
    () => AuthBloc(
      registerUseCase: sl(),
      loginUseCase: sl(),
      verifyCodeUseCase: sl(),
      resendCodeUseCase: sl(),
      checkIdentificationExistsUseCase: sl(),
      checkAvailabilityUseCase: sl(),
      checkSocialAuthUseCase: sl(),
      registerSocialUseCase: sl(),
      getUserProfileUseCase: sl(),
      updateProfileUseCase: sl(),
      changePasswordUseCase: sl(),
      forgotPasswordUseCase: sl(),
      resetPasswordUseCase: sl(),
      validatePasswordTokenUseCase: sl(),
      savePinUseCase: sl(),
      verifyPinUseCase: sl(),
      changePinUseCase: sl(),
      updateBiometricStatusUseCase: sl(),
      getBiometricStatusUseCase: sl(),
      forgotPinUseCase: sl(),
      resetPinUseCase: sl(),
      logoutSessionUseCase: sl(),
      tokenStorage: sl(),
      userCache: sl(),
      logger: sl(),
      confirmProfilePictureUseCase: sl(),
      uploadProfilePictureUseCase: sl(),
    ),
  );

  sl.registerLazySingleton(() => RegisterUseCase(sl()));
  sl.registerLazySingleton(() => LoginUseCase(sl()));
  sl.registerLazySingleton(() => LogoutUseCase(sl()));
  sl.registerLazySingleton(
    () => LogoutSessionUseCase(
      sessionStateCleaner: sl(),
      socialSessionService: sl(),
      logoutUseCase: sl(),
      detachPushInstallation: () =>
          sl<PushNotifications>().detachInstallation(),
    ),
  );
  sl.registerLazySingleton(() => CheckAuthStatusUseCase(sl()));
  sl.registerLazySingleton(() => VerifyCodeUseCase(sl()));
  sl.registerLazySingleton(() => ResendCodeUseCase(sl()));
  sl.registerLazySingleton(() => CheckIdentificationExistsUseCase(sl()));
  sl.registerLazySingleton(() => CheckAvailabilityUseCase(sl()));
  sl.registerLazySingleton(() => CheckSocialAuthUseCase(sl()));
  sl.registerLazySingleton(() => RegisterSocialUseCase(sl()));
  sl.registerLazySingleton(() => GetUserProfileUseCase(sl()));
  sl.registerLazySingleton(() => UpdateProfileUseCase(sl()));
  sl.registerLazySingleton(() => ChangePasswordUseCase(sl()));
  sl.registerLazySingleton(() => ForgotPasswordUseCase(sl()));
  sl.registerLazySingleton(() => ResetPasswordUseCase(sl()));
  sl.registerLazySingleton(() => ValidatePasswordTokenUseCase(sl()));
  sl.registerLazySingleton(() => SavePinUseCase(sl()));
  sl.registerLazySingleton(() => VerifyPinUseCase(sl()));
  sl.registerLazySingleton(() => ChangePinUseCase(sl()));
  sl.registerLazySingleton(() => UpdateBiometricStatusUseCase(sl()));
  sl.registerLazySingleton(() => GetBiometricStatusUseCase(sl()));
  sl.registerLazySingleton(() => ForgotPinUseCase(sl()));
  sl.registerLazySingleton(() => ResetPinUseCase(sl()));
  sl.registerLazySingleton(() => ValidatePinTokenUseCase(sl()));
  sl.registerLazySingleton(() => ConfirmProfilePictureUseCase(sl()));
  sl.registerLazySingleton(
    () => UploadProfilePictureUseCase(
      repository: sl(),
      mediaFileService: sl(),
      fileUploader: sl(),
    ),
  );
  sl.registerLazySingleton(() => S3UploadService());

  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(remoteDataSource: sl(), tokenStorage: sl()),
  );

  sl.registerLazySingleton<UserCache>(() => UserCacheImpl(sl()));

  sl.registerLazySingleton<SessionStateCleaner>(
    () => CallbackSessionStateCleaner(() {
      sl<AnimalCubit>().reset();
      sl<MedicalDocumentsRepository>().clearCache();
      sl<AnimalWeightService>().clearCache();
      sl<HistoricalAnimalPhotoStore>().clearMemory();
      sl<IncomingTransferPreviewRepository>().clear();
      sl<AnimalTransferRepository>().clearSessionState();
      sl<TransferNotificationsCubit>().clear();
    }),
  );

  sl.registerLazySingleton<SocialSessionService>(
    () => SocialSessionServiceImpl(
      googleSignIn: GoogleSignIn(
        serverClientId: dotenv.env['GOOGLE_SERVER_CLIENT_ID'],
      ),
      microsoftAuthService: sl(),
      logger: sl(),
    ),
  );

  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSourceImpl(apiClient: sl(), logger: sl()),
  );

  sl.registerFactory(
    () => LocationsCubit(
      getCountriesUseCase: sl(),
      getDepartmentsByCountryUseCase: sl(),
      getCitiesByDepartmentUseCase: sl(),
    ),
  );

  sl.registerLazySingleton(() => GetCountriesUseCase(repository: sl()));
  sl.registerLazySingleton(
    () => GetDepartmentsByCountryUseCase(repository: sl()),
  );
  sl.registerLazySingleton(
    () => GetCitiesByDepartmentUseCase(repository: sl()),
  );

  sl.registerLazySingleton<LocationsRepository>(
    () =>
        LocationsRepositoryImpl(remoteDataSource: sl(), localDataSource: sl()),
  );

  sl.registerLazySingleton<LocationsRemoteDataSource>(
    () => LocationsRemoteDataSourceImpl(apiClient: sl()),
  );

  sl.registerLazySingleton<LocationsLocalDataSource>(
    () => LocationsLocalDataSourceImpl(sharedPreferences: sl()),
  );

  // — Animals feature —
  sl.registerLazySingleton(
    () => AnimalCubit(
      createAnimalUseCase: sl(),
      getAnimalsByOwnerUseCase: sl(),
      getAnimalByIdUseCase: sl(),
      updateAnimalUseCase: sl(),
      deleteAnimalPictureUseCase: sl(),
      searchAnimalsUseCase: sl(),
      uploadAnimalPictureUseCase: sl(),
      historicalAnimalLoader: sl(),
    ),
  );

  sl.registerLazySingleton(() => CreateAnimalUseCase(sl()));
  sl.registerLazySingleton(() => GetAnimalsByOwnerUseCase(sl()));
  sl.registerLazySingleton(() => GetAnimalByIdUseCase(sl()));
  sl.registerLazySingleton(() => UpdateAnimalUseCase(sl()));
  sl.registerLazySingleton(() => ConfirmAnimalPictureUseCase(sl()));
  sl.registerLazySingleton(() => DeleteAnimalPictureUseCase(sl()));
  sl.registerLazySingleton(() => SearchAnimalsUseCase(sl()));
  sl.registerLazySingleton(
    () => UploadAnimalPictureUseCase(
      repository: sl(),
      mediaFileService: sl(),
      fileUploader: sl(),
    ),
  );

  sl.registerLazySingleton<AnimalRepository>(
    () => AnimalRepositoryImpl(
      remoteDataSource: sl(),
      writeAccess: sl(),
      onWeightChanged: (id) =>
          sl<AnimalWeightService>().invalidateAnimals([id]),
    ),
  );

  sl.registerLazySingleton<AnimalRemoteDataSource>(
    () => AnimalRemoteDataSourceImpl(apiClient: sl()),
  );
  sl.registerLazySingleton<AnimalWriteAccess>(
    () => RemoteAnimalWriteAccess(sl()),
  );
  sl.registerLazySingleton<MedicalDocumentWriteAccess>(
    () => RemoteMedicalDocumentWriteAccess(sl(), sl()),
  );

  // — Catalogs feature —
  sl.registerLazySingleton(
    () => CatalogsCubit(
      getSpeciesUseCase: sl(),
      getBreedsBySpeciesUseCase: sl(),
      getHousingTypesUseCase: sl(),
      getAnimalPurposesUseCase: sl(),
      getTemperamentsUseCase: sl(),
      getAdoptionSourcesUseCase: sl(),
      getIdentificationTypesUseCase: sl(),
      getRegistrationAssociationsUseCase: sl(),
    ),
  );

  sl.registerLazySingleton(() => GetSpeciesUseCase(repository: sl()));
  sl.registerLazySingleton(() => GetBreedsBySpeciesUseCase(repository: sl()));
  sl.registerLazySingleton(() => GetHousingTypesUseCase(repository: sl()));
  sl.registerLazySingleton(() => GetAnimalPurposesUseCase(repository: sl()));
  sl.registerLazySingleton(() => GetTemperamentsUseCase(repository: sl()));
  sl.registerLazySingleton(() => GetAdoptionSourcesUseCase(repository: sl()));
  sl.registerLazySingleton(
    () => GetIdentificationTypesUseCase(repository: sl()),
  );
  sl.registerLazySingleton(
    () => GetRegistrationAssociationsUseCase(repository: sl()),
  );

  sl.registerLazySingleton<CatalogsRepository>(
    () => CatalogsRepositoryImpl(remoteDataSource: sl()),
  );

  sl.registerLazySingleton<CatalogsRemoteDataSource>(
    () => CatalogsRemoteDataSourceImpl(apiClient: sl()),
  );

  // — Diary feature —
  sl.registerFactory(
    () => DiaryCubit(
      historicalDiaryUseCase: sl(),
      getDiaryEntriesUseCase: sl(),
      createDiaryEntryUseCase: sl(),
      updateDiaryEntryUseCase: sl(),
      deleteDiaryEntryUseCase: sl(),
      deleteAttachmentUseCase: sl(),
      uploadDiaryAttachmentUseCase: sl(),
    ),
  );
  sl.registerLazySingleton(() => GetDiaryEntriesUseCase(sl()));
  sl.registerLazySingleton(() => CreateDiaryEntryUseCase(sl()));
  sl.registerLazySingleton(() => UpdateDiaryEntryUseCase(sl()));
  sl.registerLazySingleton(() => DeleteDiaryEntryUseCase(sl()));
  sl.registerLazySingleton(() => DeleteAttachmentUseCase(sl()));
  sl.registerLazySingleton(
    () => UploadDiaryAttachmentUseCase(
      repository: sl(),
      mediaFileService: sl(),
      fileUploader: sl(),
    ),
  );
  sl.registerLazySingleton<DiaryRepository>(
    () => DiaryRepositoryImpl(remoteDataSource: sl(), writeAccess: sl()),
  );
  sl.registerLazySingleton<DiaryRemoteDataSource>(
    () => DiaryRemoteDataSourceImpl(apiClient: sl()),
  );

  // — Shared files feature —
  sl.registerFactory(
    () => SharedFilesCubit(
      getInitialSharedFilesUseCase: sl(),
      observeSharedFilesUseCase: sl(),
      pickManualSharedFileUseCase: sl(),
      exportSharedFileAnalysisPdfUseCase: sl(),
    ),
  );
  sl.registerLazySingleton(() => GetInitialSharedFilesUseCase(sl()));
  sl.registerLazySingleton(() => ObserveSharedFilesUseCase(sl()));
  sl.registerLazySingleton(() => PickManualSharedFileUseCase(sl()));
  sl.registerLazySingleton(() => ExportSharedFileAnalysisPdfUseCase(sl()));
  sl.registerLazySingleton(() => SaveSharedFileAnalysesPdfUseCase(sl()));
  sl.registerLazySingleton<SharedFilesRepository>(
    () => SharedFilesRepositoryImpl(sl(), sl(), sl()),
  );
  sl.registerLazySingleton<SharedFilesPlatformDataSource>(
    () => SharedFilesPlatformDataSourceImpl(),
  );
  sl.registerLazySingleton<ManualFilePickerDataSource>(
    () => ManualFilePickerDataSourceImpl(),
  );
  sl.registerLazySingleton<SharedFileExportDataSource>(
    () => SharedFileExportDataSourceImpl(
      pdfBuilder: sl(),
      sharePlus: SharePlus.instance,
    ),
  );
  sl.registerLazySingleton(() => SharedFilePdfBuilder());

  // — Medical documents feature —
  sl.registerFactory(
    () => MedicalDocumentFlowCubit(
      analyzeUseCase: sl(),
      analyzeReplacementUseCase: sl(),
      getDocumentUseCase: sl(),
      getRelatedDocumentsUseCase: sl(),
      reviewUseCase: sl(),
      reviewReplacementUseCase: sl(),
      pendingLocalDataSource: sl(),
    ),
  );
  sl.registerFactory(
    () => AnimalMedicalDocumentsCubit(
      getDocumentsUseCase: sl(),
      historicalDocumentsUseCase: sl(),
    ),
  );
  sl.registerFactory(
    () => MedicalDocumentDetailCubit(
      getRelatedDocumentsUseCase: sl(),
      deleteDocumentUseCase: sl(),
      loadOriginalUseCase: sl(),
      ensureEditableUseCase: sl(),
    ),
  );
  sl.registerLazySingleton(() => AnalyzeMedicalDocumentUseCase(sl()));
  sl.registerLazySingleton(
    () => AnalyzeMedicalDocumentReplacementUseCase(sl()),
  );
  sl.registerLazySingleton(() => GetMedicalFieldCatalogUseCase(sl()));
  sl.registerLazySingleton(
    () => MedicalDocumentAnalysisPresenter(getFieldCatalog: sl()),
  );
  sl.registerLazySingleton(() => GetMedicalDocumentUseCase(sl()));
  sl.registerLazySingleton(() => EnsureMedicalDocumentEditableUseCase(sl()));
  sl.registerLazySingleton(() => GetRelatedMedicalDocumentsUseCase(sl()));
  sl.registerLazySingleton(
    () => GetMedicalDocumentRejectionReasonsUseCase(sl()),
  );
  sl.registerLazySingleton(() => SubmitMedicalDocumentAiFeedbackUseCase(sl()));
  sl.registerLazySingleton(() => ReviewMedicalDocumentUseCase(sl()));
  sl.registerLazySingleton(() => ReviewMedicalDocumentReplacementUseCase(sl()));
  sl.registerLazySingleton(() => GetAnimalMedicalDocumentsUseCase(sl()));
  sl.registerLazySingleton(() => GetMedicalDocumentDownloadUriUseCase(sl()));
  sl.registerLazySingleton(
    () => LoadMedicalDocumentOriginalUseCase(
      repository: sl(),
      fileLoader: sl(),
      historicalRepository: sl(),
    ),
  );
  sl.registerLazySingleton(() => DeleteMedicalDocumentUseCase(sl()));
  sl.registerLazySingleton(() => SaveMedicalDocumentOriginalUseCase(sl()));
  sl.registerLazySingleton<MedicalDocumentFileSaver>(
    () => MedicalDocumentFileSaverImpl(dio: Dio()),
  );
  sl.registerLazySingleton<MedicalDocumentFileLoader>(
    () => MedicalDocumentFileLoaderImpl(dio: Dio()),
  );
  sl.registerLazySingleton<MedicalDocumentsRepository>(
    () => MedicalDocumentsRepositoryImpl(
      remoteDataSource: sl(),
      writeAccess: sl(),
      onClinicalHistoryAccepted: (ids) =>
          sl<AnimalWeightService>().invalidateAnimals(ids),
    ),
  );
  sl.registerLazySingleton<MedicalDocumentsRemoteDataSource>(
    () => MedicalDocumentsRemoteDataSourceImpl(
      apiClient: sl(),
      responseLogger: sl(),
    ),
  );
  sl.registerLazySingleton(() => MedicalDocumentResponseLogger(logger: sl()));
  sl.registerLazySingleton<PendingMedicalDocumentLocalDataSource>(
    () => PendingMedicalDocumentLocalDataSourceImpl(sharedPreferences: sl()),
  );
  sl.registerLazySingleton<MedicalDocumentAiFeedbackLocalDataSource>(
    () => MedicalDocumentAiFeedbackLocalDataSourceImpl(sharedPreferences: sl()),
  );

  sl.registerLazySingleton<FlutterSecureStorage>(
    () => const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    ),
  );
  sl.registerLazySingleton<TokenStorage>(() => TokenStorage(sl()));

  sl.registerLazySingleton<MediaFileService>(
    () => const MediaFileServiceImpl(),
  );
  sl.registerLazySingleton<FileUploader>(() => sl<S3UploadService>());

  sl.registerLazySingleton<MicrosoftAuthService>(
    () => MicrosoftAuthService(logger: sl()),
  );

  sl.registerLazySingleton<AppleAuthService>(
    () => AppleAuthService(logger: sl()),
  );

  final String baseUrl = dotenv.env['API_BASE_URL'] ?? 'http://localhost:3000';
  final int connectTimeout = int.parse(dotenv.env['CONNECT_TIMEOUT'] ?? '60');
  final int receiveTimeout = int.parse(dotenv.env['RECEIVE_TIMEOUT'] ?? '60');
  final int sendTimeout = int.parse(dotenv.env['SEND_TIMEOUT'] ?? '60');

  sl.registerLazySingleton(() => Logger());
  sl.registerLazySingleton<AppLogger>(() => AppLoggerImpl(sl()));

  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: Duration(seconds: connectTimeout),
      receiveTimeout: Duration(seconds: receiveTimeout),
      sendTimeout: Duration(seconds: sendTimeout),
    ),
  );

  dio.interceptors.addAll([
    AuthInterceptor(tokenStorage: sl<TokenStorage>(), dio: dio),
    ApiLogInterceptor(logger: sl<Logger>()),
  ]);

  sl.registerLazySingleton(() => dio);
  sl.registerLazySingleton(() => ApiClient(dio: dio, logger: sl<Logger>()));
  sl.registerLazySingleton(() => AnimalWeightService(sl()));
  sl.registerLazySingleton<AgendaRepository>(() => AgendaRepositoryImpl(sl()));
  sl.registerLazySingleton<AnimalGenealogyRepository>(
    () =>
        AnimalGenealogyRepositoryImpl(sl<ApiClient>(), sl<MediaFileService>()),
  );
  sl.registerLazySingleton<FirebasePushNotifications>(
    () => FirebasePushNotifications(
      PushInstallationRegistry(sl(), sl()),
      sl(),
      sl(),
      sl<TokenStorage>().getUserId,
    ),
    dispose: (service) => service.dispose(),
  );
  sl.registerLazySingleton<PushNotifications>(
    () => sl<FirebasePushNotifications>(),
  );
  sl.registerLazySingleton(
    () => AnimalTransferRemoteDataSource(sl<ApiClient>()),
  );
  sl.registerLazySingleton<AnimalTransferRepository>(
    () => AnimalTransferRepositoryImpl(
      sl<AnimalTransferRemoteDataSource>(),
      animalsRemote: sl<AnimalRemoteDataSource>(),
      onOwnershipChanged: (ids) {
        sl<MedicalDocumentsRepository>().invalidateAnimals(ids);
        sl<AnimalWeightService>().invalidateAnimals(ids);
      },
      onNotificationsChanged: () =>
          sl<TransferNotificationsCubit>().invalidate(),
    ),
  );
  sl.registerLazySingleton<AnimalHistoryRepository>(
    () => AnimalHistoryCache(sl<AnimalTransferRepository>()),
  );
  sl.registerLazySingleton(
    () => TransferNotificationsCubit(
      sl<AnimalTransferRepository>(),
      onAnimalOwnershipChanged: (accountId) {
        final animals = sl<AnimalCubit>();
        if (animals.currentOwnerId != accountId) return;
        unawaited(
          animals.loadAnimals(accountId, forceRefresh: true, silent: true),
        );
      },
    ),
    dispose: (cubit) => cubit.close(),
  );
  sl.registerLazySingleton<IncomingTransferPreviewRepository>(
    () => IncomingTransferCache(
      sl<AnimalTransferRepository>(),
      preloadImage: preloadTransferPicture,
    ),
  );
  sl.registerLazySingleton<HistoricalAnimalPhotoStore>(
    () => HistoricalAnimalPhotoCache(
      readAccountId: () async => (await sl<UserCache>().read())?.id,
    ),
  );
  sl.registerLazySingleton(() => DownloadHistoricalFileUseCase(sl()));
  sl.registerLazySingleton(
    () => LoadHistoricalAnimalUseCase(sl(), photos: sl(), downloadFile: sl()),
  );
  sl.registerLazySingleton(() => GetHistoricalDiaryUseCase(sl()));
  sl.registerLazySingleton(() => GetHistoricalDocumentsUseCase(sl()));
  sl.registerLazySingleton(
    () => LoadAnimalPhotoUseCase(
      photos: sl(),
      downloadFile: sl(),
      getAnimal: sl(),
    ),
  );
  sl.registerLazySingleton<TransferPendingMedicalWork>(
    () => TransferPendingMedicalWorkImpl(
      sl<PendingMedicalDocumentLocalDataSource>(),
    ),
  );
  sl.registerLazySingleton<HistoricalFileSaveService>(
    () => HistoricalFileSaver(),
  );
}
