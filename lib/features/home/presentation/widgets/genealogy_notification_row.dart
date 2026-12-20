import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/presentation/utils/genealogy_request_text.dart';
import 'package:animal_record/features/home/presentation/utils/notification_date_label.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:flutter/material.dart';
import 'package:animal_record/core/widgets/display/app_user_avatar.dart';

class GenealogyNotificationRow extends StatelessWidget {
  const GenealogyNotificationRow({
    super.key,
    required this.item,
    required this.request,
    required this.code,
    required this.species,
    this.onRead,
    this.onOpen,
    required this.showActions,
    this.onDecide,
  });

  final NotificationItem item;
  final GenealogyRequest? request;
  final String code;
  final String species;
  final VoidCallback? onRead;
  final VoidCallback? onOpen;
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
    NotificationItem.genealogyAccepted ||
    NotificationItem.genealogyResponseAccepted => true,
    'ANIMAL_GENEALOGY_REJECTED' ||
    NotificationItem.genealogyResponseRejected => false,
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

  TextSpan _siblingEstablished(String from, String to) {
    final useNotice =
        item.type == NotificationItem.genealogyLinkAdded ||
        item.type == NotificationItem.genealogyAccepted ||
        item.type == NotificationItem.genealogyResponseAccepted;
    return _emphasis(
      useNotice && item.title.trim().isNotEmpty
          ? item.title
          : 'Vínculo de hermanos establecido',
      '\n${useNotice && item.text.trim().isNotEmpty ? item.text : '$from y $to ahora son hermanos.'}',
    );
  }

  TextSpan _message(GenealogyRequest? details, bool? outcome, bool? decision) {
    final sibling = item.genealogySibling;
    if (item.type == NotificationItem.genealogyLinkAdded) {
      if (sibling != null) {
        return _siblingEstablished(sibling.sourceName, sibling.targetName);
      }
      final actor = item.genealogyAdditionActorName?.trim();
      final name = actor == null || actor.isEmpty ? 'Un tutor' : actor;
      return _emphasis(
        item.title.trim().isEmpty ? 'Vínculo agregado' : item.title,
        '\n${item.text.trim().isEmpty ? '$name agregó un vínculo de genealogía.' : item.text}',
      );
    }
    if (item.type == NotificationItem.genealogyLinkRemoved) {
      final actor = item.genealogyRemovalActorName?.trim();
      final name = actor == null || actor.isEmpty ? 'Un tutor' : actor;
      return _emphasis(
        item.title.trim().isEmpty ? 'Vínculo eliminado' : item.title,
        '\n${item.text.trim().isEmpty ? '$name eliminó un vínculo de genealogía.' : item.text}',
      );
    }
    if (sibling != null ||
        details?.relationship == GenealogyRelationship.sibling) {
      if (details == null) {
        return _emphasis('Solicitud de vínculo de hermanos', '');
      }
      final from = sibling?.sourceName ?? details.sourceName;
      final to = sibling?.targetName ?? details.targetName;
      if (details.status == 'ACCEPTED') return _siblingEstablished(from, to);
      if (details.status == 'PENDING' || details.status == 'READY') {
        return details.incoming
            ? _emphasis(
                _tutorName ?? 'Otro tutor',
                ' quiere vincular a $from y $to como hermanos.',
              )
            : _emphasis(
                'Solicitud pendiente',
                '\nVincular a $from y $to como hermanos.',
              );
      }
      if (details.status == 'REJECTED') {
        if ((item.type == NotificationItem.genealogyRejected ||
                item.type == NotificationItem.genealogyResponseRejected) &&
            item.title.trim().isNotEmpty &&
            item.text.trim().isNotEmpty) {
          return _emphasis(item.title, '\n${item.text}');
        }
        return _emphasis(
          details.incoming && decision == false ? 'Rechazaste' : 'Se rechazó',
          ' la solicitud de parentesco para vincular a $from y $to como hermanos.',
        );
      }
      return _emphasis('Solicitud de vínculo de hermanos', '');
    }
    if (details == null ||
        (item.type != NotificationItem.genealogyReceived && outcome == null)) {
      final title = switch (item.type) {
        'ANIMAL_GENEALOGY_REJECTED' ||
        NotificationItem.genealogyResponseRejected =>
          'Solicitud de parentesco rechazada',
        'ANIMAL_GENEALOGY_EXPIRED' => 'Solicitud de parentesco vencida',
        _ => 'Solicitud de parentesco',
      };
      return TextSpan(text: title, style: AppTypography.body4Bold);
    }
    final action = genealogyLinkAction(details);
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
    final date = formatNotificationDate(item.createdAt);
    final subtitle = date == null ? 'Genealogía' : 'Genealogía - $date';
    final status = switch (item.type) {
      NotificationItem.genealogyResponseRejected when decision == true =>
        'Solicitud rechazada',
      NotificationItem.genealogyReceived => switch (details?.status) {
        'READY' when details?.parentProcessId != null =>
          'Pendiente de las demás aprobaciones',
        'PENDING' when details?.awaitingOtherApproval == true =>
          'Pendiente de la otra aprobación',
        'REJECTED' when decision == true => 'Solicitud rechazada',
        'CANCELLED' => 'Solicitud cancelada',
        'EXPIRED' => 'Solicitud vencida',
        _ => null,
      },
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
      onTap: onOpen ?? onRead,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, AppSpacing.s, AppSpacing.m, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                if (_tutorName case final name?)
                  AppUserAvatar(
                    name: name,
                    size: 42,
                    borderRadius: 21,
                    imageUrl: request?.incoming == true
                        ? request?.senderProfilePictureUrl
                        : request?.responderProfilePictureUrl,
                  )
                else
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
