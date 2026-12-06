import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/home/domain/repositories/animal_genealogy_repository.dart';
import 'package:animal_record/features/home/domain/usecases/get_animal_by_id_usecase.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_genealogy_screen.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_family_icon_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class GenealogyRequestScreen extends StatefulWidget {
  final AnimalGenealogyRepository repository;
  final String requestId;
  final String? animalId;

  const GenealogyRequestScreen({
    super.key,
    required this.repository,
    required this.requestId,
    this.animalId,
  });

  static Future<void> open(
    NavigatorState navigator,
    String requestId, {
    String? animalId,
  }) => navigator.push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => GenealogyRequestScreen(
        repository: di.sl<AnimalGenealogyRepository>(),
        requestId: requestId,
        animalId: animalId,
      ),
    ),
  );

  static Future<bool> openGenealogy(
    BuildContext context,
    AnimalGenealogyRepository repository,
    String animalId, {
    bool Function()? canNavigate,
  }) async {
    final result = await di.sl<GetAnimalByIdUseCase>()(animalId);
    if (!context.mounted || canNavigate?.call() == false) return false;
    return result.fold<Future<bool>>((_) async => false, (animal) async {
      if (animal.id != animalId) return false;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AnimalGenealogyScreen(
            animal: AnimalModel.fromEntity(animal),
            repository: repository,
          ),
        ),
      );
      return true;
    });
  }

  @override
  State<GenealogyRequestScreen> createState() => _GenealogyRequestScreenState();
}

class _GenealogyRequestScreenState extends State<GenealogyRequestScreen> {
  late final String? _accountId;
  late Future<GenealogyRequest> _request = _load();
  bool _saving = false;
  String? _error;

  String? _account(AuthState? session) =>
      session is AuthSuccess ? session.user.id : null;

  bool get _sameAccount =>
      _accountId == _account(context.read<AuthBloc?>()?.state);

  @override
  void initState() {
    super.initState();
    _accountId = _account(context.read<AuthBloc?>()?.state);
  }

  Future<GenealogyRequest> _load() =>
      widget.repository.request(widget.requestId);

  Future<GenealogyRequest> _reloadAfterConflict(
    GenealogyRequest request,
  ) async {
    final updated = await _load();
    if (request.familyPartner != null || request.familyChild != null) {
      await widget.repository.familyBranches(request.targetAnimalId);
    }
    return updated;
  }

  Future<void> _decide(bool accept, GenealogyRequest request) async {
    if (_saving ||
        !_sameAccount ||
        !request.incoming ||
        request.status != 'PENDING') {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.decide(request.id, accept: accept);
      if (!mounted || !_sameAccount) return;
      setState(() {
        _request = _load();
      });
      if (accept) {
        final opened = await GenealogyRequestScreen.openGenealogy(
          context,
          widget.repository,
          widget.animalId ?? request.targetAnimalId,
          canNavigate: () => mounted && _sameAccount,
        );
        if (!opened && mounted) {
          setState(
            () => _error =
                'El vínculo se confirmó. Abre el árbol desde la ficha del animal.',
          );
        }
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.statusCode == 409) {
          _request = _reloadAfterConflict(request);
        } else {
          _error = 'No se pudo guardar la decisión. Intenta de nuevo.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo actualizar la solicitud.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_accountId != _account(context.watch<AuthBloc?>()?.state)) {
      return const SizedBox.shrink();
    }
    return PopScope(
      canPop: !_saving,
      child: ModalPageLayout(
        title: 'Solicitud de parentesco',
        onClose: _saving ? () {} : () => Navigator.pop(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: FutureBuilder<GenealogyRequest>(
            future: _request,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _request = _load();
                    }),
                    child: const Text('No se pudo cargar. Reintentar'),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting ||
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final request = snapshot.data!;
              final role = switch (request.relationship) {
                GenealogyRelationship.father => 'Padre',
                GenealogyRelationship.mother => 'Madre',
                GenealogyRelationship.parent => 'Progenitor',
                GenealogyRelationship.partner => 'Pareja',
                GenealogyRelationship.child => 'Cría',
                GenealogyRelationship.sibling => 'Hermano/a',
              };
              final status = switch (request.status) {
                'PENDING' => 'Confirmación pendiente',
                'ACCEPTED' => 'Solicitud aceptada',
                'REJECTED' => 'Solicitud rechazada',
                'CANCELLED' => 'Solicitud cancelada',
                'EXPIRED' => 'Solicitud vencida',
                _ => 'Estado no disponible',
              };
              final family = request.familyPartner;
              final roleDetails = [
                'Parentesco solicitado · $role',
                if (family?.inviteChildrenSeparately == true)
                  'Cada cría se aprobará por separado al confirmar la pareja.',
                if (family != null && family.children.isNotEmpty)
                  'Crías · ${family.children.map((child) => child.name).join(', ')}',
              ].join('\n');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipOval(
                      child: AnimalFamilyIconBox(
                        family: '',
                        code: request.incoming
                            ? request.targetCode
                            : request.sourceCode,
                        size: 56,
                        iconSize: 32,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Animal de origen · ${request.sourceName}'),
                  Text(
                    'Animal a vincular · ${request.familyChild?.child.name ?? request.targetName}',
                  ),
                  Text(roleDetails),
                  const SizedBox(height: 16),
                  Text(
                    request.closureReason == 'OWNER_CHANGED'
                        ? '$status · Cambió la propiedad del animal.'
                        : status,
                  ),
                  if (_error case final message?) Text(message),
                  if (request.incoming && request.status == 'PENDING') ...[
                    const SizedBox(height: 24),
                    CustomButton(
                      text: 'Confirmar',
                      isLoading: _saving,
                      onPressed: () => _decide(true, request),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => _decide(false, request),
                      child: const Text('Rechazar'),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
