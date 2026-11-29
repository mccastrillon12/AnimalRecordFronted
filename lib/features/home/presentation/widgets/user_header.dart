import 'package:flutter/material.dart';
import 'package:animal_record/features/home/presentation/cubit/animal_transfer_notifications_cubit.dart';
import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/widgets/display/app_user_avatar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'notification_bell.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import '../../../../features/auth/presentation/bloc/auth_bloc.dart';
import '../../../../features/auth/presentation/bloc/auth_state.dart';

class UserHeader extends StatelessWidget {
  const UserHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final unread =
        context.watch<TransferNotificationsCubit?>()?.state.unreadCount ?? 0;
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.backgroundDegrade),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 168,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxxl, bottom: 0),
                child: Image.asset(
                  'assets/Logo/Imagotipo_blanco.png',
                  width: AppSpacing.iconSizeMedium,
                  height: 28,
                  fit: BoxFit.contain,
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.l,
                  vertical: AppSpacing.m,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () =>
                          Navigator.pushNamed(context, AppRoutes.profile),
                      child: BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          final user = state is AuthSuccess ? state.user : null;
                          return AppUserAvatar(
                            name: user?.name ?? '',
                            imageUrl: user?.profilePicture,
                          );
                        },
                      ),
                    ),

                    const SizedBox(width: AppSpacing.xs),

                    Expanded(
                      child: BlocBuilder<AuthBloc, AuthState>(
                        buildWhen: (previous, current) {
                          if (current is AuthSuccess ||
                              previous is AuthSuccess) {
                            return true;
                          }
                          return false;
                        },
                        builder: (context, state) {
                          String name = 'Usuario';
                          String role = 'Propietario';

                          if (state is AuthSuccess) {
                            name = state.user.name;
                            if (state.user.roles.isNotEmpty) {
                              role =
                                  state.user.roles.first ==
                                      'PROPIETARIO_MASCOTA'
                                  ? 'Propietario'
                                  : state.user.roles.first;
                            }
                          }

                          return GestureDetector(
                            onTap: () =>
                                Navigator.pushNamed(context, AppRoutes.profile),
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 21,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: RichText(
                                      text: TextSpan(
                                        children: [
                                          TextSpan(
                                            text: 'Hola, ',
                                            style: AppTypography.heading2
                                                .copyWith(
                                                  color: AppColors.white
                                                      .withValues(alpha: 0.54),
                                                  fontWeight: FontWeight.normal,
                                                ),
                                          ),
                                          TextSpan(
                                            text: _formatName(name),
                                            style: AppTypography.heading2
                                                .copyWith(
                                                  color: AppColors.white,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                ),

                                const SizedBox(height: AppSpacing.xxs),

                                Container(
                                  height: 21,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    role,
                                    style: AppTypography.body4.copyWith(
                                      color: AppColors.primaryAzulClaro,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    SizedBox(
                      width: 42,
                      height: 42,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: NotificationBell(unread: unread),
                        tooltip: 'Notificaciones',
                        onPressed: () => Navigator.pushNamed(
                          context,
                          AppRoutes.notifications,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatName(String name) {
    if (name.isEmpty) return '';
    final parts = name.trim().split(RegExp(r'\s+'));
    final limitedParts = parts.take(3);

    final formattedParts = limitedParts.map((part) {
      if (part.isEmpty) return '';
      return part[0].toUpperCase() + part.substring(1).toLowerCase();
    });

    return formattedParts.join(' ');
  }
}
