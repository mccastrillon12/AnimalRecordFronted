enum GenealogyRelationship {
  father,
  mother,
  parent,
  partner,
  child,
  sibling;

  String get apiValue => name.toUpperCase();

  bool get isParent => this == father || this == mother || this == parent;

  static GenealogyRelationship parse(Object? value) =>
      values.byName((value as String).toLowerCase());
}

class GenealogyFamilyPartner {
  final String id;
  final String name;
  final DateTime? createdAt;

  const GenealogyFamilyPartner({
    required this.id,
    required this.name,
    this.createdAt,
  });
}

class GenealogyRelative {
  final String id;
  final String? memberId;
  final String name;
  final GenealogyRelationship relationship;
  final String? anchorId;
  final String? relativeAnimalId;
  final String? code;
  final DateTime? birthDate;
  final DateTime? deathDate;
  final String? sex;
  final bool? isAlive;
  final String? photoRevision;
  final String? profilePictureUrl;
  final String? tutorName;
  final bool isManual;
  final bool readOnly;
  final bool pending;
  final DateTime? createdAt;
  final GenealogyFamilyPartner? familyPartner;
  final String? familyPartnerId;
  final String? familyBranchId;
  final String? treeAnimalId;
  final List<String>? parentIds;
  final int? approximateAgeMinMonths;
  final int? approximateAgeMaxMonths;

  const GenealogyRelative({
    required this.id,
    this.memberId,
    required this.name,
    required this.relationship,
    this.anchorId,
    this.relativeAnimalId,
    this.code,
    this.birthDate,
    this.deathDate,
    this.sex,
    this.isAlive,
    this.photoRevision,
    this.profilePictureUrl,
    this.tutorName,
    this.isManual = false,
    this.readOnly = false,
    this.pending = false,
    this.createdAt,
    this.familyPartner,
    this.familyPartnerId,
    this.familyBranchId,
    this.treeAnimalId,
    this.parentIds,
    this.approximateAgeMinMonths,
    this.approximateAgeMaxMonths,
  });
}

class GenealogyCandidate {
  final bool unknownBirthDate;
  final int? approximateAgeMinMonths;
  final int? approximateAgeMaxMonths;
  final String? sex;
  final String? species;
  final String id;
  final String name;
  final String code;
  final bool sameOwner;
  final String? profilePictureUrl;
  final String? ownerName;
  final String? ownerEmail;
  final DateTime? birthDate;
  final bool? isAlive;
  final DateTime? deathDate;

  const GenealogyCandidate({
    this.unknownBirthDate = false,
    this.approximateAgeMinMonths,
    this.approximateAgeMaxMonths,
    this.sex,
    this.species,
    required this.id,
    required this.name,
    required this.code,
    required this.sameOwner,
    this.profilePictureUrl,
    this.ownerName,
    this.ownerEmail,
    this.birthDate,
    this.isAlive,
    this.deathDate,
  });
}

enum GenealogySex { male, female }

class GenealogyRequest {
  final String id;
  final String sourceName;
  final String? sourceAnimalId;
  final String targetName;
  final String targetAnimalId;
  final String sourceCode;
  final String targetCode;
  final String? senderName;
  final String? senderProfilePictureUrl;
  final String? responderName;
  final String? responderProfilePictureUrl;
  final GenealogyRelationship relationship;
  final String status;
  final bool incoming;
  final String? closureReason;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? resolvedAt;
  final String? linkId;
  final GenealogyFamilyInvitation? familyPartner;
  final GenealogyChildInvitation? familyChild;
  final GenealogyApprovals? approvals;
  final String? initiatorAnimalId;
  final String? familyBranchId;
  final GenealogyParentProcess? parentProcess;
  final String? parentProcessId;

  final bool initiatedByChild;

  GenealogyRelative? get completionChild {
    final partner = familyPartner;
    if (partner == null || partner.inviteChildrenSeparately) return null;
    final child = partner.children.singleOrNull;
    return parentProcessId != null ||
            initiatorAnimalId != null ||
            child?.isManual == true
        ? child
        : null;
  }

  bool get canDecide =>
      incoming &&
      status == 'PENDING' &&
      parentProcess == null &&
      (approvals?.canDecide ??
          (parentProcessId == null && completionChild == null));
  bool get awaitingOtherApproval =>
      status == 'PENDING' && approvals?.viewerDecision == 'ACCEPT';

  String codeFor(String? animalId) {
    final child = familyChild?.child ?? completionChild;
    if (animalId != null) {
      if (child?.relativeAnimalId == animalId) return child?.code ?? '';
      if (sourceAnimalId == animalId) return sourceCode;
      if (targetAnimalId == animalId) return targetCode;
    }
    return incoming ? targetCode : sourceCode;
  }

  const GenealogyRequest({
    required this.id,
    required this.sourceName,
    this.sourceAnimalId,
    required this.targetName,
    required this.targetAnimalId,
    this.sourceCode = '',
    this.targetCode = '',
    this.senderName,
    this.senderProfilePictureUrl,
    this.responderName,
    this.responderProfilePictureUrl,
    required this.relationship,
    required this.status,
    required this.incoming,
    this.closureReason,
    this.createdAt,
    this.expiresAt,
    this.resolvedAt,
    this.linkId,
    this.familyPartner,
    this.familyChild,
    this.approvals,
    this.initiatorAnimalId,
    this.familyBranchId,
    this.parentProcess,
    this.parentProcessId,
    this.initiatedByChild = false,
  });
}

typedef GenealogyApprovals = ({
  int requiredCount,
  int accepted,
  bool canDecide,
  String? viewerDecision,
});

typedef GenealogyFamilyInvitation = ({
  List<GenealogyRelative> children,
  bool inviteChildrenSeparately,
  List<String> childRequestIds,
});

typedef GenealogyParentProcess = ({
  String id,
  String status,
  List<({String childId, String requestId, String status})> children,
});

typedef GenealogyChildInvitation = ({
  GenealogyRelative child,
  String? partnerRequestId,
  String? familyBranchId,
});

class PersistentGenealogyBranch {
  final String id;
  final GenealogyRelative root;
  final GenealogyRelative? partner;
  final GenealogyRelative? pendingPartner;
  final GenealogyParentProcess? pendingParentProcess;
  final bool allowsChildWrites;
  final List<GenealogyRelative> pendingChildren;
  final List<GenealogyRelative> children;
  final bool partnershipEnded;
  final String? confirmedPartnerRequestId;
  final String? partnerInitiatorAnimalId;
  final String revision;

  const PersistentGenealogyBranch({
    required this.id,
    required this.root,
    this.partner,
    this.pendingPartner,
    this.pendingParentProcess,
    this.allowsChildWrites = false,
    this.pendingChildren = const [],
    required this.children,
    required this.revision,
    this.partnershipEnded = false,
    this.confirmedPartnerRequestId,
    this.partnerInitiatorAnimalId,
  });
}

class GenealogyBranchReadFailure implements Exception {
  final List<PersistentGenealogyBranch> branches;
  final Object cause;

  const GenealogyBranchReadFailure(this.branches, this.cause);
}

typedef ConnectedGenealogy = ({
  List<GenealogyRelative> relatives,
  List<PersistentGenealogyBranch> branches,
});

class GenealogyMemberInput {
  final String? animalId;
  final ManualGenealogyRelative? manual;

  const GenealogyMemberInput.registered(String id)
    : animalId = id,
      manual = null;
  const GenealogyMemberInput.manual(ManualGenealogyRelative details)
    : manual = details,
      animalId = null;
}

class ManualGenealogyRelative {
  final String name;
  final GenealogyRelationship relationship;
  final String? anchorId;
  final GenealogySex? sex;
  final DateTime? birthDate;
  final (int, int)? approximateAge;
  final DateTime? deathDate;
  final bool isAlive;
  final String? familyPartnerId;

  const ManualGenealogyRelative({
    required this.name,
    required this.relationship,
    this.anchorId,
    required this.sex,
    this.birthDate,
    this.approximateAge,
    this.deathDate,
    required this.isAlive,
    this.familyPartnerId,
  });
}

typedef GenealogyTreeReader =
    Future<List<GenealogyRelative>> Function(
      String animalId, {
      String? periodId,
      bool registeredOnly,
    });

enum GenealogyWriteFailure implements Exception {
  forbidden,
  missing,
  parentLimit,
  parentageApprovalUnverified,
  speciesMismatch,
  speciesUnknown,
  conflict,
  unsupportedPartner,
  invalidData,
  rejected,
}

enum GenealogySection {
  manualRelatives,
  registeredLinks,
  familyBranches,
  outgoingRequests,
}

typedef GenealogyReadError =
    void Function(String animalId, GenealogySection section);

typedef ManualGenealogyDetails = ({
  GenealogyRelative relative,
  Duration? photoValidity,
});

abstract interface class AnimalGenealogyRepository {
  Future<void> updateManual(
    String treeAnimalId,
    String manualId,
    Map<String, Object?> changes,
  );

  Future<ManualGenealogyDetails> manualDetails(
    String animalId,
    String manualId, {
    String? familyBranchId,
    String? connectedAnimalId,
    List<String> via = const [],
  });

  GenealogyTreeReader beginTreeRead({GenealogyReadError? onError});
  Future<List<GenealogyRelative>> tree(String animalId, {String? periodId});
  Future<List<PersistentGenealogyBranch>> familyBranches(
    String animalId, {
    String? periodId,
  });
  Future<GenealogyRelative> connectedDetail(
    String rootId,
    String relativeId, {
    List<String> via = const [],
  });
  Future<ConnectedGenealogy> connected(
    String rootId,
    String relativeId, {
    List<String> via = const [],
  });
  Future<PersistentGenealogyBranch> createBranch(
    String animalId,
    String intentId, {
    GenealogyMemberInput? child,
  });
  Future<PersistentGenealogyBranch> addBranchMember(
    String animalId,
    String branchId,
    GenealogyMemberInput member,
    String intentId, {
    required bool partner,
    String? childAnimalId,
  });
  Future<void> requestFirstParent(
    String animalId,
    String parentAnimalId,
    String intentId,
  );

  Future<void> requestBranchPartner(
    String animalId,
    String branchId,
    String candidateId,
    String intentId, {
    bool inviteChildrenSeparately = false,
    String? childAnimalId,
    String? manualChildId,
  });
  Future<void> requestFamilyCompletion(
    String animalId,
    String intentId, {
    required String rootAnimalId,
    required String candidateAnimalId,
    required String childAnimalId,
  });
  Future<void> requestFamilyChild(
    String animalId,
    GenealogyMemberInput child,
    String intentId, {
    String? branchId,
    String? partnerAnimalId,
    bool associateConfirmed = false,
    bool linkExistingChild = false,
  });
  Future<Set<String>> confirmedChildIds(String animalId);
  Future<GenealogyCandidate?> findAnimal(String animalId, String code);
  Future<List<GenealogyCandidate>> suggestAnimals(
    String animalId,
    String query,
  );
  Future<String> createManual(
    String animalId,
    ManualGenealogyRelative relative,
    String intentId,
  );
  Future<String> uploadPhoto(
    String animalId,
    String relativeId,
    String path,
    String intentId, {
    String? photoRevision,
  });
  Future<void> unlink(
    String animalId,
    String relativeAnimalId,
    GenealogyRelationship relationship,
  );
  Future<void> deleteManualRelative(String animalId, String relativeId);

  Future<void> removeBranchMember(
    String animalId,
    String branchId,
    String memberId,
    GenealogyRelationship relationship,
    String intentId,
  );
  Future<String?> photo(String animalId, String relativeId, {String? periodId});
  Future<void> link(
    String animalId,
    GenealogyCandidate candidate,
    GenealogyRelationship relationship,
    String intentId, {
    String? familyPartnerId,
  });
  Future<void> cancel(String requestId);
  Future<GenealogyRequest> request(String requestId);
  Future<List<GenealogyRequest>> requests({required bool incoming});
  Future<GenealogyRequest> decide(String requestId, {required bool accept});
}
