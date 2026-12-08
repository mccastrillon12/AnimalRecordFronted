import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:flutter/material.dart';

class GenealogyNotificationRow extends StatelessWidget {
  const GenealogyNotificationRow({
    super.key,
    required this.item,
    required this.request,
    required this.code,
    required this.species,
    this.onRead,
    required this.showActions,
    this.onDecide,
  });

  final NotificationItem item;
  final GenealogyRequest? request;
  final String code;
  final String species;
  final VoidCallback? onRead;
  final bool showActions;
  final ValueChanged<bool>? onDecide;

  String? get _tutorName {
    final details = request;
    final name =
        (details?.incoming == true
                ? details?.senderName
                : details?.responderName)
            ?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  bool? _outcome(GenealogyRequest? details) => switch (item.type) {
    'ANIMAL_GENEALOGY_ACCEPTED' || 'ANIMAL_GENEALOGY_RESPONSE_ACCEPTED' => true,
    'ANIMAL_GENEALOGY_REJECTED' ||
    'ANIMAL_GENEALOGY_RESPONSE_REJECTED' => false,
    NotificationItem.genealogyReceived => switch (details?.status) {
      'ACCEPTED' => true,
      'REJECTED' => false,
      _ => null,
    },
    _ => null,
  };

  bool? _viewerDecision(GenealogyRequest details, bool? outcome) {
    if (!details.incoming) return outcome;
    return switch (details.approvals?.viewerDecision) {
      'ACCEPT' || 'ACCEPTED' => true,
      'REJECT' || 'REJECTED' => false,
      _ => (details.approvals?.requiredCount ?? 1) == 1 ? outcome : null,
    };
  }

  String _linkAction(GenealogyRequest details) {
    final from = details.sourceName;
    final to = details.targetName;
    final child = details.familyChild?.child;
    if (details.initiatedByChild) {
      return 'vincular a $to como progenitor de $from';
    }
    return switch (details.relationship) {
      GenealogyRelationship.partner when details.completionChild != null =>
        'vincular a $from y $to como pareja y a ${details.completionChild!.name} como su cría',
      GenealogyRelationship.partner => 'vincular a $from y $to como pareja',
      GenealogyRelationship.child
          when child != null &&
              child.relativeAnimalId != details.targetAnimalId =>
        'vincular a ${child.name} como cría de $from y $to',
      GenealogyRelationship.child => 'vincular a $to como cría de $from',
      GenealogyRelationship.sibling =>
        'vincular a $to como cría de los mismos progenitores de $from',
      _ => 'vincular a $to como progenitor de $from',
    };
  }

  TextSpan _message(GenealogyRequest? details, bool? outcome, bool? decision) {
    if (item.type == NotificationItem.genealogyLinkRemoved) {
      final actor = item.genealogyRemovalActorName?.trim();
      final name = actor == null || actor.isEmpty ? 'Un tutor' : actor;
      return _emphasis(
        item.title.trim().isEmpty ? 'Vínculo eliminado' : item.title,
        '\n${item.text.trim().isEmpty ? '$name eliminó un vínculo de genealogía.' : item.text}',
      );
    }
    if (details == null ||
        (item.type != NotificationItem.genealogyReceived && outcome == null)) {
      final title = switch (item.type) {
        'ANIMAL_GENEALOGY_ACCEPTED' ||
        'ANIMAL_GENEALOGY_RESPONSE_ACCEPTED' => 'Parentesco confirmado',
        'ANIMAL_GENEALOGY_REJECTED' || 'ANIMAL_GENEALOGY_RESPONSE_REJECTED' =>
          'Solicitud de parentesco rechazada',
        'ANIMAL_GENEALOGY_EXPIRED' => 'Solicitud de parentesco vencida',
        _ => 'Solicitud de parentesco',
      };
      return TextSpan(text: title, style: AppTypography.body4Bold);
    }
    final action = _linkAction(details);
    if (decision != null) {
      if (details.incoming) {
        return _emphasis(
          decision ? 'Aceptaste' : 'Rechazaste',
          ' la solicitud de parentesco para $action.',
        );
      }
      final verb = decision ? 'aceptó' : 'rechazó';
      return _emphasis(
        _tutorName ?? 'El otro tutor',
        ' $verb la solicitud de parentesco para $action.',
      );
    }
    if (outcome != null) {
      final verb = outcome ? 'aceptó' : 'rechazó';
      return _emphasis('Se $verb', ' la solicitud de parentesco para $action.');
    }
    final from = details.sourceName;
    final to = details.targetName;
    final message =
        details.relationship == GenealogyRelationship.partner &&
            details.completionChild == null
        ? ' indicó un vínculo de pareja entre $from y $to.'
        : ' quiere $action.';
    final extra =
        details.relationship == GenealogyRelationship.partner &&
            details.familyPartner?.inviteChildrenSeparately == true
        ? ' Cada cría se aprobará por separado.'
        : '';
    return _emphasis(_tutorName ?? 'Otro tutor', '$message$extra');
  }

  TextSpan _emphasis(String lead, String rest) => TextSpan(
    children: [
      TextSpan(text: lead, style: AppTypography.body4Bold),
      TextSpan(text: rest),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final details = request;
    final outcome = _outcome(details);
    final decision = details == null ? null : _viewerDecision(details, outcome);
    final date = item.createdAt?.toLocal();
    final subtitle = date == null
        ? 'Genealogía'
        : 'Genealogía · ${MaterialLocalizations.of(context).formatShortMonthDay(date)}';
    final status = item.type != NotificationItem.genealogyReceived
        ? null
        : switch (details?.status) {
            'PENDING' when details?.awaitingOtherApproval == true =>
              'Pendiente de la otra aprobación',
            'REJECTED' when decision == true => 'Solicitud rechazada',
            'CANCELLED' => 'Solicitud cancelada',
            'EXPIRED' => 'Solicitud vencida',
            _ => null,
          };
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
    );
    final buttonText = AppTypography.body5.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return InkWell(
      onTap: onRead,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, AppSpacing.s, AppSpacing.m, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipOval(
                  child: AnimalFamilyIconBox(
                    family: '',
                    species: species,
                    code: code,
                    size: 42,
                    iconSize: 24,
                  ),
                ),
                if (item.readAt == null)
                  const Positioned(
                    top: 2,
                    right: 1,
                    child: CircleAvatar(
                      radius: 4,
                      backgroundColor: AppColors.secondaryCoral,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    _message(details, outcome, decision),
                    style: AppTypography.body4.copyWith(
                      color: AppColors.primaryIndigo,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: AppTypography.body6.copyWith(
                      color: AppColors.greyMedio,
                    ),
                  ),
                  if (status != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(status, style: AppTypography.body6),
                    ),
                  if (showActions)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 16,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryFrances,
                              backgroundColor: AppColors.bgHielo,
                              side: const BorderSide(
                                color: AppColors.primaryFrances,
                              ),
                              shape: buttonShape,
                              minimumSize: const Size(114, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              textStyle: buttonText,
                            ),
                            onPressed: onDecide == null
                                ? null
                                : () => onDecide!(false),
                            child: const Text('Rechazar'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.secondaryCoral,
                              foregroundColor: AppColors.white,
                              shape: buttonShape,
                              minimumSize: const Size(114, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              textStyle: buttonText,
                            ),
                            onPressed: onDecide == null
                                ? null
                                : () => onDecide!(true),
                            child: Text(
                              details?.completionChild == null
                                  ? 'Confirmar'
                                  : 'Aceptar',
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
