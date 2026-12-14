import 'package:bloc/bloc.dart';
import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import '../../../../shared/session/current_interface.dart';

// Events
abstract class MenuEvent extends Equatable {
  const MenuEvent();
  @override
  List<Object?> get props => [];
}

class MenuLoadRequested extends MenuEvent {
  const MenuLoadRequested();
}

class MenuModuleSelected extends MenuEvent {
  const MenuModuleSelected({required this.index});
  final int index;
  @override
  List<Object?> get props => [index];
}

class MenuInterfaceSelected extends MenuEvent {
  const MenuInterfaceSelected({required this.interfaceItem, this.moduleIndex});
  final MenuInterface interfaceItem;

  /// Módulo em que a tela foi clicada (MENU.E3.P1, PM-29): a mesma tela pode estar em mais de um módulo, e o menu marca o de onde
  /// ela foi aberta (`UX-NAV-02`). null = o módulo aberto não muda.
  final int? moduleIndex;
  @override
  List<Object?> get props => [interfaceItem, moduleIndex];
}

/// Recolhe/mostra a 2ª coluna do menu lateral (interfaces do módulo) — onda D
/// da densidade (D-DL7). Clicar num módulo também a mostra de novo.
class MenuInterfacesCollapseToggled extends MenuEvent {
  const MenuInterfacesCollapseToggled();
}

// States
abstract class MenuState extends Equatable {
  const MenuState();
  @override
  List<Object?> get props => [];
}

class MenuInitial extends MenuState {}

class MenuLoading extends MenuState {}

class MenuLoaded extends MenuState {
  const MenuLoaded({
    required this.modules,
    this.selectedModuleIndex,
    this.selectedInterface,
    this.interfacesCollapsed = false,
  });

  final List<MenuModule> modules;
  final int? selectedModuleIndex;

  /// Interface aberta no frame de renderização (decisão 21).
  final MenuInterface? selectedInterface;

  /// 2ª coluna do menu lateral recolhida (D-DL7). Na gaveta não se aplica.
  final bool interfacesCollapsed;

  MenuModule? get selectedModule => selectedModuleIndex != null &&
          selectedModuleIndex! >= 0 &&
          selectedModuleIndex! < modules.length
      ? modules[selectedModuleIndex!]
      : null;

  MenuLoaded copyWith({
    int? selectedModuleIndex,
    MenuInterface? selectedInterface,
    bool? interfacesCollapsed,
  }) =>
      MenuLoaded(
        modules: modules,
        selectedModuleIndex: selectedModuleIndex ?? this.selectedModuleIndex,
        selectedInterface: selectedInterface ?? this.selectedInterface,
        interfacesCollapsed: interfacesCollapsed ?? this.interfacesCollapsed,
      );

  @override
  List<Object?> get props => [modules, selectedModuleIndex, selectedInterface, interfacesCollapsed];
}

/// Falha na carga dos menus. Carrega o [failure] INTEIRO (Framework de
/// Mensagens, R7): a natureza (técnico × corrigível) deriva do desfecho na
/// ponte de feedback — a tela mostra o dialog e mantém o corpo neutro.
class MenuError extends MenuState {
  const MenuError({required this.failure});
  final Failure failure;

  /// Mensagem (pode ser chave i18n `core.errors.*` — a UI traduz).
  String get message => failure.message;

  @override
  List<Object?> get props => [failure];
}

/// Menus 100% vindos das APIs (decisões 1, 21) — nada hard-coded: o arranjo do
/// GET /api/core/menus (setes-api) com o veredito do GET /v1/access (auth-api;
/// AUTH.E3.P2), pelo `AccessMenuRepository` ligado no `HomeModule`.
class MenuBloc extends Bloc<MenuEvent, MenuState> {
  MenuBloc({required this.usecase}) : super(MenuInitial()) {
    on<MenuLoadRequested>(_onLoad);
    on<MenuModuleSelected>(_onModuleSelected);
    on<MenuInterfaceSelected>(_onInterfaceSelected);
    on<MenuInterfacesCollapseToggled>(_onInterfacesCollapseToggled);
  }

  final GetMenusUsecase usecase;

  Future<void> _onLoad(MenuLoadRequested event, Emitter<MenuState> emit) async {
    emit(MenuLoading());
    final result = await usecase();
    result.fold(
      (failure) => emit(MenuError(failure: failure)),
      (modules) {
        // D-PV17: o menu é a fonte dos privilégios da tela aberta — liga a tela atual ao item dela
        CurrentInterface.menu = modules;
        emit(MenuLoaded(modules: modules));
      },
    );
  }

  /// Trocar de módulo mostra a 2ª coluna de novo (o clique pede as telas dele).
  void _onModuleSelected(MenuModuleSelected event, Emitter<MenuState> emit) {
    final current = state;
    if (current is MenuLoaded) {
      emit(MenuLoaded(modules: current.modules, selectedModuleIndex: event.index));
    }
  }

  void _onInterfacesCollapseToggled(MenuInterfacesCollapseToggled event, Emitter<MenuState> emit) {
    final current = state;
    if (current is MenuLoaded) {
      emit(current.copyWith(interfacesCollapsed: !current.interfacesCollapsed));
    }
  }

  /// Grava a tela e o módulo de onde ela veio: a gaveta abre telas de qualquer módulo, e ao alargar a janela a coluna mostra esse
  /// módulo com a tela marcada — não a cópia dela no módulo que estava aberto antes. Com o módulo vindo, a 2ª coluna se mostra de
  /// novo, como no clique de módulo ([_onModuleSelected]).
  void _onInterfaceSelected(MenuInterfaceSelected event, Emitter<MenuState> emit) {
    final current = state;
    if (current is MenuLoaded) {
      emit(current.copyWith(
        selectedInterface: event.interfaceItem,
        selectedModuleIndex: event.moduleIndex,
        interfacesCollapsed: event.moduleIndex != null ? false : null,
      ));
    }
  }
}
