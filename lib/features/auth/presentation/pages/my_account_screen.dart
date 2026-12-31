import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/inputs/custom_text_field.dart';
import '../../../../core/utils/string_formatters.dart';
import '../../domain/entities/user_entity.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';
import '../bloc/auth_event.dart';
import '../widgets/phone_input_field.dart';
import '../widgets/register_steps/registration_field.dart';
import '../../../../core/validators/phone_input.dart';
import '../../../../features/locations/presentation/cubit/locations_cubit.dart';
import '../../../../features/locations/presentation/cubit/locations_state.dart';
import '../../../../core/widgets/buttons/custom_button.dart';
import 'change_password_screen.dart';
import 'change_pin_screen.dart';
import '../../../../core/widgets/display/data_value_box.dart';
import 'package:animal_record/core/utils/error_display.dart';
import '../../../../core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/core/utils/validation_utils.dart';
import '../../../../core/constants/country_constants.dart';
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:animal_record/core/constants/app_strings.dart';

class MyAccountScreen extends StatefulWidget {
  const MyAccountScreen({super.key});

  @override
  State<MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<MyAccountScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;

  late FocusNode _phoneFocusNode;
  late FocusNode _emailFocusNode;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _emailFieldKey = GlobalKey();
  final GlobalKey _phoneFieldKey = GlobalKey();
  bool _phoneEdited = false;

  String? _selectedPhoneCountryId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nameController = TextEditingController()..addListener(_onFieldChanged);
    _emailController = TextEditingController()..addListener(_onFieldChanged);
    _phoneController = TextEditingController()..addListener(_onFieldChanged);
    _phoneFocusNode = FocusNode();
    _emailFocusNode = FocusNode();

    context.read<LocationsCubit>().fetchCountries();

    final authState = context.read<AuthBloc>().state;
    if (authState is AuthSuccess) {
      final user = authState.user;
      _nameController.text = StringFormatters.formatName(user.name);

      // Quick sync strip (works without countries list)
      if (user.authMethod == 'PHONE') {
        _phoneController.text = CountryConstants.stripDialCode(user.cellPhone);
        if (user.email.isNotEmpty) _emailController.text = user.email;
        _selectedPhoneCountryId = user.countryId;
      } else {
        _emailController.text = user.email;
        if (user.cellPhone.isNotEmpty) {
          _phoneController.text = CountryConstants.stripDialCode(
            user.cellPhone,
          );
        }
        if (user.countryId.isNotEmpty) {
          _selectedPhoneCountryId = user.countryId;
        }
      }

      // Async: strip again more precisely once countries are loaded
      _stripDialCodeAsync(user);
    }
  }

  /// After fetching countries we can strip the exact country dialCode,
  /// e.g. both Colombia (+57) and US (+1) are stripped correctly.
  Future<void> _stripDialCodeAsync(UserEntity user) async {
    final cubit = context.read<LocationsCubit>();
    await cubit.fetchCountries();
    if (!mounted) return;

    final locState = cubit.state;
    if (locState is LocationsLoaded && user.countryId.isNotEmpty) {
      try {
        final country = locState.countries.firstWhere(
          (c) => c.id == user.countryId,
        );
        final purePrefix = country.dialCode.replaceAll('+', '');
        if (_phoneController.text.startsWith(purePrefix)) {
          _phoneController.text = _phoneController.text.substring(
            purePrefix.length,
          );
        }
      } catch (_) {}
    }
  }

  void _onFieldChanged() {
    setState(() {});
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // Called by the system when keyboard appears/disappears
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
      if (keyboardHeight > 0) {
        final double toolbarHeight = Theme.of(context).platform == TargetPlatform.iOS ? 45.0 : 0.0;
        if (_emailFocusNode.hasFocus) {
          _scrollToField(_emailFieldKey, keyboardHeight);
        } else if (_phoneFocusNode.hasFocus) {
          _scrollToField(_phoneFieldKey, keyboardHeight + toolbarHeight);
        }
      }
    });
  }

  void _scrollToField(GlobalKey key, double keyboardHeight) {
    final fieldContext = key.currentContext;
    if (fieldContext == null) return;
    if (!_scrollController.hasClients) return;

    final RenderBox renderBox = fieldContext.findRenderObject() as RenderBox;
    final fieldPosition = renderBox.localToGlobal(Offset.zero);
    final fieldBottom = fieldPosition.dy + renderBox.size.height;

    final screenHeight = MediaQuery.of(context).size.height;
    final visibleBottom = screenHeight - keyboardHeight;

    if (fieldBottom > visibleBottom - 5) {
      final scrollNeeded = fieldBottom - visibleBottom + 5;
      final targetScroll = _scrollController.offset + scrollNeeded;
      final maxScroll = _scrollController.position.maxScrollExtent;

      _scrollController.animateTo(
        targetScroll.clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  }

  bool _hasChangesAndValid(UserEntity user) {
    final isPhoneLogin = user.authMethod == 'PHONE';

    final currentName = _nameController.text.trim();
    final originalName = StringFormatters.formatName(user.name);
    final nameChanged = currentName != originalName;
    final isNameValid = currentName.isNotEmpty;

    // Phone/country change — applicable to all auth methods
    final currentPhone = _phoneController.text.trim();
    final originalCleanPhone = user.cellPhone.isNotEmpty
        ? CountryConstants.stripDialCode(user.cellPhone)
        : '';
    final phoneChanged = !isPhoneLogin && currentPhone != originalCleanPhone;
    final countryChanged =
        _selectedPhoneCountryId != null &&
        _selectedPhoneCountryId != user.countryId;
    final isPhoneValid = isPhoneLogin || PhoneInput.dirty(currentPhone).isValid;

    // Email change (phone-login users can update email)
    bool emailChanged = false;
    bool isEmailValid = true;
    if (isPhoneLogin) {
      final currentEmail = _emailController.text.trim();
      emailChanged = currentEmail != user.email;
      isEmailValid = currentEmail.isEmpty || _isValidEmail(currentEmail);
    }

    final hasAnyChange =
        nameChanged || phoneChanged || emailChanged || countryChanged;
    final areAllFieldsValid = isNameValid && isPhoneValid && isEmailValid;

    return hasAnyChange && areAllFieldsValid;
  }

  @override
  void didChangeDependencies() {
    // Moved to initState
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameController.removeListener(_onFieldChanged);
    _emailController.removeListener(_onFieldChanged);
    _phoneController.removeListener(_onFieldChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _phoneFocusNode.dispose();
    _emailFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatSecurityDate(DateTime? date) {
    if (date == null) return '';
    final months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    final month = months[date.month - 1];
    final day = date.day.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$month $day, $year';
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthSuccess && state is! PasswordChangeSuccess) {
          if (state.updateError != null) {
            String errorMsg = state.updateError!;
            bool showPrefix = true;
            
            final currentPhone = _phoneController.text.trim();
            final originalCleanPhone = state.user.cellPhone.isNotEmpty
                ? CountryConstants.stripDialCode(state.user.cellPhone)
                : '';
            final phoneChanged = currentPhone != originalCleanPhone && currentPhone.isNotEmpty;

            final currentEmail = _emailController.text.trim();
            final emailChanged = currentEmail != state.user.email && currentEmail.isNotEmpty;

            if (errorMsg.contains('Error del servidor')) {
              if (emailChanged && phoneChanged) {
                errorMsg = 'Parece que este correo electrónico o número celular ya están asociados a otra cuenta.';
                showPrefix = false;
              } else if (emailChanged) {
                errorMsg = 'Parece que este correo electrónico ya está asociado a otra cuenta.';
                showPrefix = false;
              } else if (phoneChanged) {
                errorMsg = 'Parece que este número celular ya está asociado a otra cuenta.';
                showPrefix = false;
              }
            }

            ErrorDisplay.showError(context, showPrefix ? 'Error: $errorMsg' : errorMsg);
          } else if (state.isUpdating == false && state.updateError == null) {
            ErrorDisplay.showSuccess(context, 'Cambios guardados.');
            Navigator.pop(context);
          }
        }
      },
      listenWhen: (previous, current) {
        if (previous is AuthSuccess && current is AuthSuccess) {
          return previous.isUpdating == true && current.isUpdating == false;
        }
        return false;
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          if (state is! AuthSuccess) {
            return const Scaffold(body: Center(child: Text('Cargando...')));
          }

          final UserEntity user = state.user;
          final bool isUpdating = state.isUpdating;
          final bool isPhoneLogin = user.authMethod == 'PHONE';

          return KeyboardActions(
            disableScroll: true,
            config: KeyboardActionsConfig(
              keyboardActionsPlatform: KeyboardActionsPlatform.IOS,
              keyboardBarColor: const Color(0xFFD1D5DF),
              nextFocus: false,
              actions: [
                KeyboardActionsItem(
                  focusNode: _phoneFocusNode,
                  displayArrows: false,
                  displayDoneButton: false,
                  toolbarButtons: [
                    (node) {
                      return GestureDetector(
                        onTap: () => node.unfocus(),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 8.0,
                          ),
                          child: Text(
                            "Aceptar",
                            style: TextStyle(
                              color: Colors.blue,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                  ],
                ),
              ],
            ),
            child: ModalPageLayout(
              scrollController: _scrollController,
              title: 'Mi cuenta',
              scrollOnlyWithKeyboard: true,
              trailingIcon: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              bottomChild: CustomButton(
                text: 'Guardar cambios',
                isLoading: isUpdating,
                onPressed: (isUpdating || !_hasChangesAndValid(user))
                    ? null
                    : () {
                        if (_formKey.currentState!.validate()) {
                          String cellPhone = _phoneController.text.trim();
                          String? finalCountryId =
                              _selectedPhoneCountryId ??
                              (user.countryId.isNotEmpty
                                  ? user.countryId
                                  : null);

                          if (cellPhone.isNotEmpty && finalCountryId != null) {
                            final locState = context
                                .read<LocationsCubit>()
                                .state;
                            if (locState is LocationsLoaded) {
                              try {
                                final country = locState.countries.firstWhere(
                                  (c) => c.id == finalCountryId,
                                );
                                final prefix = country.dialCode;
                                final purePrefix = prefix.replaceAll('+', '');
                                String numbersOnly = cellPhone.replaceAll(
                                  RegExp(r'\D'),
                                  '',
                                );
                                if (numbersOnly.startsWith(purePrefix)) {
                                  numbersOnly = numbersOnly.substring(
                                    purePrefix.length,
                                  );
                                }
                                cellPhone = '$prefix$numbersOnly';
                              } catch (_) {}
                            }
                          }

                          final updatedData = <String, dynamic>{
                            'name': _nameController.text,
                            // Siempre enviar aunque estén vacíos para que el
                            // backend sobreescriba el valor anterior con ""
                            if (isPhoneLogin)
                              'email': _emailController.text.trim(),
                            if (!isPhoneLogin) ...{
                              'cellPhone': cellPhone,
                              if (finalCountryId != null)
                                'countryId': finalCountryId,
                            },
                          };
                          context.read<AuthBloc>().add(
                            UpdateProfileRequested(
                              userId: user.id,
                              data: updatedData,
                            ),
                          );
                        }
                      },
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      color: const Color(0xFFF4F6F9),
                      child: Text(
                        'Información de la cuenta',
                        style: AppTypography.body3.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.m),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CustomTextField(
                            controller: _nameController,
                            label: 'Nombre completo',
                            textCapitalization: TextCapitalization.words,
                          ),
                          const SizedBox(height: AppSpacing.m),

                          if (isPhoneLogin) ...[
                            Text(
                              'Celular',
                              style: AppTypography.body6.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.m),
                            DataValueBox(
                              value: user.cellPhone.isNotEmpty
                                  ? user.cellPhone
                                  : 'No registrado',
                            ),
                            const SizedBox(height: AppSpacing.m),
                            RichText(
                              text: TextSpan(
                                style: AppTypography.body6.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.5,
                                ),
                                children: [
                                  const TextSpan(
                                    text:
                                        'Si necesitas cambiar el celular de tu cuenta, escríbenos a ',
                                  ),
                                  TextSpan(
                                    text: 'support@animalrecord.com',
                                    style: AppTypography.body6.copyWith(
                                      color: AppColors.primaryFrances,
                                      decoration: TextDecoration.underline,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.l),
                            CustomTextField(
                              key: _emailFieldKey,
                              focusNode: _emailFocusNode,
                              controller: _emailController,
                              label: 'Correo electrónico (Opcional)',
                              maxLength: 50,
                              validator: ValidationUtils.validateEmail,
                            ),
                          ] else ...[
                            Text(
                              'Correo electrónico',
                              style: AppTypography.body6.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            DataValueBox(
                              value: user.email.isNotEmpty
                                  ? user.email
                                  : 'No registrado',
                            ),
                            if ([
                              'google',
                              'microsoft',
                              'apple',
                            ].contains(user.authMethod.toLowerCase())) ...[
                              const SizedBox(height: AppSpacing.m),
                              Row(
                                children: [
                                  Icon(
                                    Icons.info_rounded,
                                    color: AppColors.greyMedio,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Correo electrónico de red social',
                                    style: AppTypography.body6,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.m),
                            ] else ...[
                              const SizedBox(height: AppSpacing.m),
                            ],
                            RichText(
                              text: TextSpan(
                                style: AppTypography.body6.copyWith(),
                                children: [
                                  const TextSpan(
                                    text:
                                        'Si necesitas cambiar el correo electrónico de tu cuenta, escríbenos a ',
                                  ),
                                  TextSpan(
                                    text: 'support@animalrecord.com',
                                    style: AppTypography.body6.copyWith(
                                      color: AppColors.primaryFrances,
                                      decoration: TextDecoration.underline,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.m),
                            BlocBuilder<LocationsCubit, LocationsState>(
                              builder: (context, locationState) {
                                return registrationField((editing) => PhoneInputField(
                                  key: _phoneFieldKey,
                                  label: 'Número celular (Opcional)',
                                  controller: _phoneController,
                                  onChanged: (_) => _phoneEdited = true,
                                  focusNode: _phoneFocusNode,
                                  countries: locationState is LocationsLoaded
                                      ? locationState.countries
                                      : [],
                                  selectedCountryId: _selectedPhoneCountryId,
                                  onCountryChanged: (id) => setState(
                                    () => _selectedPhoneCountryId = id,
                                  ),
                                  maxLength: 15,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  isOptional: true,
                                  errorText:
                                      !editing && _phoneEdited &&
                                          PhoneInput.dirty(_phoneController.text.trim()).isNotValid
                                      ? AppStrings.phoneError
                                      : null,
                                ));
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.m),

                    if (user.authMethod.toLowerCase() == 'email' ||
                        user.authMethod.toLowerCase() == 'phone')
                      Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            color: const Color(0xFFF4F6F9),
                            child: Text(
                              'Contraseña',
                              style: AppTypography.body3.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      '• • • • • • • •',
                                      style: AppTypography.body3.copyWith(
                                        color: AppColors.textPrimary,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const ChangePasswordScreen(),
                                          ),
                                        );
                                      },
                                      child: Text(
                                        'Cambiar',
                                        style: AppTypography.body3.copyWith(
                                          color: AppColors.primaryFrances,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (user.securityLastUpdated != null) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'Última modificación: ${_formatSecurityDate(user.securityLastUpdated)}',
                                    style: AppTypography.body4.copyWith(
                                      color: const Color(0xFFA8AFBD),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      )
                    else if ([
                          'google',
                          'microsoft',
                          'apple',
                        ].contains(user.authMethod.toLowerCase()) &&
                        state.isBiometricEnabled)
                      Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            color: const Color(0xFFF4F6F9),
                            child: Text(
                              'PIN',
                              style: AppTypography.body3.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 10,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      '• • • •',
                                      style: AppTypography.body3.copyWith(
                                        color: AppColors.textPrimary,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const ChangePinScreen(),
                                          ),
                                        );
                                      },
                                      child: Text(
                                        'Cambiar',
                                        style: AppTypography.body3.copyWith(
                                          color: AppColors.primaryFrances,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (user.securityLastUpdated != null) ...[
                                  Text(
                                    'Última modificación: ${_formatSecurityDate(user.securityLastUpdated)}',
                                    style: AppTypography.body4.copyWith(
                                      color: AppColors.greyMedio,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    SizedBox(
                      height: MediaQuery.of(context).viewInsets.bottom > 0 && Theme.of(context).platform == TargetPlatform.iOS
                          ? 45
                          : 0,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
