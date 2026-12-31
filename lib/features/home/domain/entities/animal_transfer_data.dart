import 'package:equatable/equatable.dart';
import 'package:animal_record/core/notifications/domain/push_notifications.dart';

class TransferReason extends Equatable {
  final String code;
  final String name;
  final bool requiresComment;
  final int sortOrder;

  const TransferReason({
    required this.code,
    required this.name,
    this.requiresComment = false,
    this.sortOrder = 0,
  });

  bool get needsComment => requiresComment || code == 'OTHER';

  @override
  List<Object> get props => [code, name, requiresComment, sortOrder];
}

class TransferChallenge extends Equatable {
  final String id;
  final String channel;
  final String maskedDestination;
  final DateTime expiresAt;
  final DateTime resendAvailableAt;

  const TransferChallenge({
    required this.id,
    required this.channel,
    required this.maskedDestination,
    required this.expiresAt,
    required this.resendAvailableAt,
  });

  @override
  List<Object> get props => [
    id,
    channel,
    maskedDestination,
    expiresAt,
    resendAvailableAt,
  ];
}

class TransferAuthorization {
  final String proof;
  final DateTime expiresAt;

  const TransferAuthorization({required this.proof, required this.expiresAt});
}

class TransferRequest extends Equatable {
  final String id;
  final String status;
  final int version;
  final String recipientName;
  final String senderName;
  final String reasonName;
  final String? reasonCode;
  final String? reasonComment;
  final String? rejectionReasonCode;
  final String? rejectionComment;
  final int animalCount;
  final DateTime? decidedAt;
  final DateTime? expiresAt;
  final DateTime? expiredAt;

  const TransferRequest({
    required this.id,
    required this.status,
    required this.version,
    required this.recipientName,
    this.senderName = '',
    this.reasonName = '',
    this.reasonCode,
    this.reasonComment,
    this.rejectionReasonCode,
    this.rejectionComment,
    this.animalCount = 0,
    this.decidedAt,
    this.expiresAt,
    this.expiredAt,
  });

  @override
  List<Object?> get props => [
    id,
    status,
    version,
    recipientName,
    senderName,
    reasonName,
    reasonCode,
    reasonComment,
    rejectionReasonCode,
    rejectionComment,
    animalCount,
    decidedAt,
    expiresAt,
    expiredAt,
  ];
}

sealed class TransferAnimalAge extends Equatable {
  const TransferAnimalAge();
}

class ExactTransferAnimalAge extends TransferAnimalAge {
  final int months;
  const ExactTransferAnimalAge(this.months);

  @override
  List<Object> get props => [months];
}

class ApproximateTransferAnimalAge extends TransferAnimalAge {
  final int minMonths;
  final int maxMonths;

  const ApproximateTransferAnimalAge(this.minMonths, this.maxMonths);

  @override
  List<Object> get props => [minMonths, maxMonths];
}

class TransferItem extends Equatable {
  final String id;
  final String animalId;
  final String animalName;
  final String animalCode;
  final String? animalSpecies;
  final String? animalBreed;
  final String? animalSex;
  final String? animalImageUrl;
  final TransferAnimalAge? animalAge;
  final String status;

  const TransferItem({
    required this.id,
    required this.animalId,
    required this.animalName,
    required this.animalCode,
    this.animalSpecies,
    this.animalBreed,
    this.animalSex,
    this.animalImageUrl,
    this.animalAge,
    required this.status,
  });

  TransferItem withAnimalImageUrl(String imageUrl) => TransferItem(
    id: id,
    animalId: animalId,
    animalName: animalName,
    animalCode: animalCode,
    animalSpecies: animalSpecies,
    animalBreed: animalBreed,
    animalSex: animalSex,
    animalImageUrl: imageUrl,
    animalAge: animalAge,
    status: status,
  );

  @override
  List<Object?> get props => [
    id,
    animalId,
    animalName,
    animalCode,
    animalSpecies,
    animalBreed,
    animalSex,
    animalImageUrl,
    animalAge,
    status,
  ];
}

class TransferPage<T> {
  final List<T> items;
  final String? nextCursor;
  const TransferPage(this.items, this.nextCursor);
}

class TransferDetail {
  final TransferRequest request;
  final TransferPage<TransferItem> page;
  const TransferDetail(this.request, this.page);
}

class OwnershipPeriod extends Equatable {
  final String periodId;
  final String animalId;
  final String publicationHash;
  final DateTime endedAt;
  const OwnershipPeriod({
    required this.periodId,
    required this.animalId,
    required this.publicationHash,
    required this.endedAt,
  });

  @override
  List<Object> get props => [periodId, animalId, publicationHash, endedAt];
}

class HistoricalFile extends Equatable {
  final String fileId;
  final String? path;
  const HistoricalFile(this.fileId, this.path);

  @override
  List<Object?> get props => [fileId, path];
}

class HistoricalEntry extends Equatable {
  final String entryId;
  final String kind;
  final Map<String, dynamic> data;
  final List<HistoricalFile> media;
  const HistoricalEntry({
    required this.entryId,
    required this.kind,
    required this.data,
    required this.media,
  });

  @override
  List<Object> get props => [entryId, kind, data, media];
}

class VaccinationReminderNotification extends Equatable {
  const VaccinationReminderNotification({
    required this.documentId,
    required this.vaccinationId,
    required this.nextDoseDate,
    required this.daysBefore,
  });

  final String documentId;
  final String vaccinationId;
  final String nextDoseDate;
  final int? daysBefore;

  @override
  List<Object?> get props => [
    documentId,
    vaccinationId,
    nextDoseDate,
    daysBefore,
  ];
}

class NotificationItem extends Equatable {
  static const transferReceived = 'ANIMAL_TRANSFER_RECEIVED';
  static const senderResults = {
    'ANIMAL_TRANSFER_ACCEPTED',
    'ANIMAL_TRANSFER_REJECTED',
    'ANIMAL_TRANSFER_MIXED_RESULT',
  };
  static const genealogyReceived = 'ANIMAL_GENEALOGY_REQUEST_RECEIVED';
  static const genealogyAccepted = 'ANIMAL_GENEALOGY_ACCEPTED';
  static const genealogyRejected = 'ANIMAL_GENEALOGY_REJECTED';
  static const genealogySenderResults = {genealogyAccepted, genealogyRejected};
  static const genealogyResultTypes = {
    ...genealogySenderResults,
    genealogyResponseAccepted,
    genealogyResponseRejected,
  };
  static const genealogyResponseAccepted = 'ANIMAL_GENEALOGY_RESPONSE_ACCEPTED';
  static const genealogyResponseRejected = 'ANIMAL_GENEALOGY_RESPONSE_REJECTED';
  static const genealogyLinkRemoved = 'ANIMAL_GENEALOGY_LINK_REMOVED';
  static const genealogyLinkAdded = 'ANIMAL_GENEALOGY_LINK_ADDED';
  static const dewormingReminderType = 'ANIMAL_DEWORMING_REMINDER';
  static const vaccinationReminderType = 'ANIMAL_VACCINATION_REMINDER';
  static const calendarReminderType = calendarEventReminderType;
  static const recipientMixedResult = 'ANIMAL_TRANSFER_RECIPIENT_MIXED_RESULT';

  bool get changesOwnedAnimals => switch (type) {
    'ANIMAL_TRANSFER_EXPIRED' ||
    'ANIMAL_TRANSFER_ACCEPTED' ||
    'ANIMAL_TRANSFER_REJECTED' ||
    'ANIMAL_TRANSFER_MIXED_RESULT' ||
    recipientMixedResult ||
    'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED' => true,
    _ => false,
  };
  final String id;
  final String transferId;
  final String? genealogyRequestId;
  final String? genealogyRemovalActorName;
  final String? genealogyAdditionActorName;
  final String? genealogyAdditionFamilyBranchId;
  final String? genealogyAdditionRelativeAnimalId;
  final ({String sourceName, String targetName})? genealogySibling;
  final String? animalId;
  final String title;
  final String text;
  final DateTime? readAt;
  final DateTime? createdAt;
  final String? type;
  final List<String> itemIds;
  final VaccinationReminderNotification? vaccinationReminder;
  final String? calendarEventId;
  final String? dewormingRecordId;
  final String? dewormingDate;
  final String? dewormingAnimalName;

  bool get isGenealogy => type?.startsWith('ANIMAL_GENEALOGY_') ?? false;
  bool get isDewormingReminder => type == dewormingReminderType;
  bool get isVaccinationReminder => type == vaccinationReminderType;
  bool get isCalendarReminder => type == calendarReminderType;

  bool get isTransferInvitation =>
      type == transferReceived || type == 'TRANSFER_REQUEST_RECEIVED';

  bool get isIncomingTransfer => const {
    transferReceived,
    'ANIMAL_TRANSFER_RECIPIENT_ACCEPTED',
    'ANIMAL_TRANSFER_RECIPIENT_REJECTED',
    recipientMixedResult,
    'TRANSFER_REQUEST_RECEIVED',
  }.contains(type);
  const NotificationItem({
    required this.id,
    required this.transferId,
    this.genealogyRequestId,
    this.genealogyRemovalActorName,
    this.genealogyAdditionActorName,
    this.genealogyAdditionFamilyBranchId,
    this.genealogyAdditionRelativeAnimalId,
    this.genealogySibling,
    this.animalId,
    required this.title,
    required this.text,
    this.readAt,
    this.createdAt,
    this.type,
    this.itemIds = const [],
    this.vaccinationReminder,
    this.calendarEventId,
    this.dewormingRecordId,
    this.dewormingDate,
    this.dewormingAnimalName,
  });

  NotificationItem withReadAt(DateTime? value) => NotificationItem(
    id: id,
    transferId: transferId,
    genealogyRequestId: genealogyRequestId,
    genealogyRemovalActorName: genealogyRemovalActorName,
    genealogyAdditionActorName: genealogyAdditionActorName,
    genealogyAdditionFamilyBranchId: genealogyAdditionFamilyBranchId,
    genealogyAdditionRelativeAnimalId: genealogyAdditionRelativeAnimalId,
    genealogySibling: genealogySibling,
    animalId: animalId,
    title: title,
    text: text,
    readAt: value,
    createdAt: createdAt,
    type: type,
    itemIds: itemIds,
    vaccinationReminder: vaccinationReminder,
    calendarEventId: calendarEventId,
    dewormingRecordId: dewormingRecordId,
    dewormingDate: dewormingDate,
    dewormingAnimalName: dewormingAnimalName,
  );

  @override
  List<Object?> get props => [
    id,
    transferId,
    genealogyRequestId,
    genealogyRemovalActorName,
    genealogyAdditionActorName,
    genealogyAdditionFamilyBranchId,
    genealogyAdditionRelativeAnimalId,
    genealogySibling,
    animalId,
    title,
    text,
    readAt,
    createdAt,
    type,
    itemIds,
    vaccinationReminder,
    calendarEventId,
    dewormingRecordId,
    dewormingDate,
    dewormingAnimalName,
  ];
}
