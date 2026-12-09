import 'package:material_ui/material_ui.dart';

import '../features/analyzer/analyzer_page.dart';
import '../features/bidding/bidding_page.dart';
import '../features/duo/duo_page.dart';
import '../features/practice/practice_page.dart';
import '../features/simulation/simulation_page.dart';
import '../ui/icons.dart';

class ToolDescriptor {
  const ToolDescriptor({
    required this.id,
    required this.navLabel,
    required this.description,
    required this.icon,
    required this.enabled,
    this.group,
    this.build,
  });

  final String id;

  /// Nazwa narzędzia wszędzie, gdzie jest oferowane - szuflada, start i nagłówek czytają tę jedną.
  final String navLabel;
  final String description;
  final AppIcon icon;
  final bool enabled;

  /// Narzędzia odpowiadające na to samo pytanie stoją razem, oddzielone kreską.
  final String? group;
  final Widget Function()? build;
}

/// Dodanie narzędzia to jeden wpis tutaj; start i szuflada czytają tę listę.
final tools = <ToolDescriptor>[
  ToolDescriptor(
    id: BiddingPage.routeName,
    navLabel: 'Systemy',
    icon: AppIcon.layers,
    description: 'Twórz i edytuj systemy licytacyjne jako drzewo odzywek, waliduj je i zapisuj na serwerze.',
    enabled: true,
    build: () => const BiddingPage(),
  ),
  ToolDescriptor(
    id: SimulationPage.routeName,
    navLabel: 'Symulacja',
    icon: AppIcon.cards,
    description: 'Wygeneruj rozdania, pozwól silnikowi rozegrać licytację i przejrzyj ręce, punkty oraz przebieg licytacji.',
    enabled: true,
    build: () => const SimulationPage(),
  ),
  ToolDescriptor(
    id: PracticePage.routeName,
    navLabel: 'Ćwiczenie z botami',
    group: 'practice',
    icon: AppIcon.bot,
    description: 'Licytuj z trzema botami, jedno rozdanie na raz. Wybierz otwarcie do przećwiczenia, a karty rozdadzą się pod nie.',
    enabled: true,
    build: () => const PracticePage(),
  ),
  ToolDescriptor(
    id: DuoPage.routeName,
    navLabel: 'Ćwiczenie z partnerem',
    group: 'practice',
    icon: AppIcon.users,
    description: 'Usiądź ze znajomym jako para przeciwko dwóm botom i przećwiczcie razem wybraną gałąź otwarć.',
    enabled: true,
    build: () => const DuoPage(),
  ),
  const ToolDescriptor(
    id: 'play-vs-ai',
    navLabel: 'Gra z AI',
    icon: AppIcon.play,
    description: 'Rozegraj licytację i rozgrywkę przeciwko silnikowi. W przygotowaniu.',
    enabled: false,
  ),
  ToolDescriptor(
    id: AnalyzerPage.routeName,
    navLabel: 'Analiza rozdania',
    icon: AppIcon.search,
    description: 'Obejrzyj zapisane albo udostępnione rozdanie: wszystkie karty, licytacja i analiza DDS. Możesz też wylicytować je od nowa - sam albo botami.',
    enabled: true,
    build: () => const AnalyzerPage(),
  ),
];
