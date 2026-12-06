import 'package:animal_record/core/theme/app_colors.dart';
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
    required this.onOpen,
    required this.showActions,
    this.onDecide,
  });

  final NotificationItem item;
  final GenealogyRequest? request;
  final String code;
  final String species;
  final VoidCallback onOpen;
  final bool showActions;
  final ValueChanged<bool>? onDecide;

  TextSpan _message() {
    final incoming = request;
    if (item.type != NotificationItem.genealogyReceived || incoming == null) {
      return TextSpan(
        children: [
          TextSpan(text: item.title, style: AppTypography.body4Bold),
          if (item.text.isNotEmpty) TextSpan(text: ' ${item.text}'),
        ],
      );
    }
    final from = incoming.sourceName;
    final to = incoming.targetName;
    final name = incoming.senderName?.trim() ?? '';
    final child = incoming.familyChild?.child;
    final message = switch (incoming.relationship) {
      GenealogyRelationship.partner
          when incoming.familyPartner?.inviteChildrenSeparately == true =>
        'quiere confirmar la pareja entre $from y $to. Cada cría se aprobará por separado.',
      GenealogyRelationship.child when child != null =>
        'propone a ${child.name} como cría de $from y $to.',
      GenealogyRelationship.partner =>
        'indicó un vínculo de pareja entre $from y $to.',
      GenealogyRelationship.child =>
        'quiere vincular a $to como cría de $from.',
      GenealogyRelationship.sibling =>
        'desea vincular a $to como cría de los mismos progenitores de $from.',
      _ => 'quiere vincular a $to como progenitor de $from.',
    };
    return TextSpan(
      children: [
        TextSpan(
          text: name.isEmpty ? 'Otro tutor' : name,
          style: AppTypography.body4Bold,
        ),
        TextSpan(text: ' $message'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = item.createdAt?.toLocal();
    final subtitle = date == null
        ? 'Genealogía'
        : 'Genealogía · ${MaterialLocalizations.of(context).formatShortMonthDay(date)}';
    final status = item.type != NotificationItem.genealogyReceived
        ? null
        : switch (request?.status) {
            'ACCEPTED' => 'Solicitud confirmada',
            'REJECTED' => 'Solicitud rechazada',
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
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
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
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    _message(),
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
                            child: const Text('Confirmar'),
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
