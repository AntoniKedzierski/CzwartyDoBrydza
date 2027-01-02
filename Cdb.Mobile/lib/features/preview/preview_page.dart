import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../ui/box.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../bidding/model.dart';
import '../home/systems_view.dart';
import 'auction_tree.dart';
import 'bid_details.dart';
import 'tree_scene.dart';

/// Ściąga przy stole: system jako drzewo, po którym chodzi się kciukiem, śledząc licytację. Niczego nie da się tu zmienić.
class PreviewPage extends StatefulWidget {
  const PreviewPage({super.key, required this.systemId});

  static const routeName = '/preview';

  final String systemId;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> with SingleTickerProviderStateMixin {
  final _scene = GlobalKey<TreeSceneState>();

  /// Spis znaczeń pod przytrzymaną odzywką zajmuje cały ekran, a reszta widoku znika.
  late final _reveal = AnimationController(vsync: this, duration: Motion.legend);

  static final _header = ButtonSize.normal.height + 2 * Space.s2;

  AuctionNode? _start;
  late AuctionNode _focus;
  String? _error;

  /// Kto otworzył - od tego zależy, czyje odzywki mówią coś o partnerze.
  bool _partnerOpens = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final system = normalizeSystem(await context.read<Api>().getSystem(widget.systemId));
      if (mounted) {
        setState(() => _focus = _start = AuctionNode.start(system));
      }
    } catch (reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
    }
  }

  /// Kto inny otworzył, to inna licytacja - zaczyna się od początku.
  void _swap() {
    setState(() => _partnerOpens = !_partnerOpens);
    _scene.currentState?.restart();
  }

  bool _isPartner(AuctionNode node) => node.byOpener == _partnerOpens;

  void _open(AuctionNode node) => showBidDetails(
    context,
    node,
    speaker: _isPartner(node) ? 'mówi partner' : 'mówisz ty',
    onEnter: node == _focus ? null : () => _scene.currentState?.go(node),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    // Po drzewie chodzi się przesuwaniem w bok, także od krawędzi ekranu: systemowe cofanie wyrzucałoby stąd w połowie ruchu.
    canPop: false,
    child: Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hiding(
              Container(
                height: _header,
                padding: const EdgeInsets.symmetric(horizontal: Space.s3, vertical: Space.s2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: Space.s3,
                  children: [
                    AppButton(label: 'Wstecz', icon: AppIcon.back, iconOnly: true, framed: false, onPressed: () => Navigator.of(context).pop()),
                    Flexible(
                      child: AppButton(label: _partnerOpens ? 'Otwiera partner' : 'Otwierasz ty', icon: AppIcon.swap, onPressed: _swap),
                    ),
                  ],
                ),
              ),
            ),
            _hiding(const Divider()),
            Expanded(
              child: switch ((_start, _error)) {
                (_, final String error) => RetryNote(text: error, onRetry: _load),
                (null, _) => const Center(child: Loading()),
                (final AuctionNode start, _) when start.next.isEmpty => const Center(child: SuitedText('Ten system nie ma jeszcze otwarć.')),
                (final AuctionNode start, _) => _tree(start),
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _hiding(Widget child) => AnimatedBuilder(
    animation: _reveal,
    builder: (context, child) => IgnorePointer(
      ignoring: _reveal.value > 0,
      child: Opacity(opacity: (1 - _reveal.value * 2).clamp(0, 1), child: child),
    ),
    child: child,
  );

  Widget _tree(AuctionNode start) {
    final partner = _partnerOpens ? _focus.opener : _focus.responder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: TreeScene(
                  key: _scene,
                  start: start,
                  onFocus: (node) => setState(() => _focus = node),
                  onOpen: _open,
                  reveal: _reveal,
                  room: EdgeInsets.only(top: _header, bottom: _Auction.height),
                  note: _Note(_focus, speaker: _isPartner(_focus) ? 'Partner' : 'Ty'),
                ),
              ),
              // Na niskim ekranie i przy powiększonym tekście panele maleją, zamiast zasłonić drzewo.
              FractionallySizedBox(
                heightFactor: 0.25,
                alignment: Alignment.topCenter,
                child: IgnorePointer(
                  child: _hiding(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.s4, Space.s3, Space.s4, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: Space.s3,
                        children: [
                          for (final (panel, corner) in [
                            (_PartnerPanel('Partner min.', partner.lower, unknown: HandRange.any.lower), Alignment.topLeft),
                            (_PartnerPanel('Partner maks.', partner.upper, unknown: HandRange.any.upper), Alignment.topRight),
                          ])
                            Expanded(
                              child: FittedBox(fit: BoxFit.scaleDown, alignment: corner, child: panel),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _hiding(_Auction(_focus, onTap: (node) => _scene.currentState?.go(node))),
      ],
    );
  }
}

/// Opis wybranej odzywki: kto ją mówi i co znaczy.
class _Note extends StatelessWidget {
  const _Note(this.node, {required this.speaker});

  final AuctionNode node;
  final String speaker;

  static const _most = 3;

  @override
  Widget build(BuildContext context) {
    if (node.isStart) {
      return const Text('Przesuń w dół, żeby wybrać otwarcie.', textAlign: TextAlign.center);
    }
    final conventions = {for (final bid in node.meanings) bid.convention?.trim() ?? ''}..remove('');
    final meanings = {for (final bid in node.meanings) bid.condition?.trim() ?? ''}..remove('');
    final forcing = forcingOf(node);
    final shown = meanings.length > _most ? meanings.take(_most - 1) : meanings;

    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.s1,
      children: [
        SuitedText([speaker, ...conventions].join(' · '), style: AppText.heading, textAlign: TextAlign.center),
        for (final meaning in shown) SuitedText(meaning, textAlign: TextAlign.center),
        if (shown.length < meanings.length) Text('i jeszcze ${meanings.length - shown.length} - stuknij po resztę', textAlign: TextAlign.center),
        if (forcing.isNotEmpty) Text(forcing, style: AppText.strong, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Dotychczasowa licytacja, karta po karcie. Stuknięcie wraca do tej odzywki.
class _Auction extends StatelessWidget {
  const _Auction(this.node, {required this.onTap});

  final AuctionNode node;
  final ValueChanged<AuctionNode> onTap;

  static final height = ButtonSize.normal.height + Space.s3 * 2;

  @override
  Widget build(BuildContext context) {
    final card = ButtonSize.normal.height;
    return Container(
      height: height,
      alignment: Alignment.center,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // Długa licytacja pokazuje koniec, bo to o nim się myśli.
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: Space.s4),
        child: Row(
          children: [
            for (final bid in node.auction) ...[
              if (!bid.parent!.isStart) Container(width: Space.s3, height: 1, color: AppColors.ink(context)),
              Semantics(
                button: true,
                label: 'Licytacja: ${bid.label}',
                excludeSemantics: true,
                onTap: () => onTap(bid),
                child: Box(
                  filled: bid == node,
                  onTap: () => onTap(bid),
                  child: Container(
                    constraints: BoxConstraints(minWidth: card + Space.s2, minHeight: card, maxHeight: card),
                    padding: const EdgeInsets.symmetric(horizontal: Space.s2),
                    alignment: Alignment.center,
                    child: BidText(type: bid.type, color: bid.color, value: bid.value, fontSize: AppText.base, bold: true),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Co wiadomo o ręce partnera z jednej strony: najmniej albo najwięcej. Kreska - nic nie wiadomo.
class _PartnerPanel extends StatelessWidget {
  const _PartnerPanel(this.title, this.bounds, {required this.unknown});

  final String title;
  final List<int> bounds;
  final List<int> unknown;

  @override
  Widget build(BuildContext context) => Box(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s3, vertical: Space.s2),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppText.strong),
            for (final (index, suit) in handColumns)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [HandColumnMark(suit), _Bound(bounds[index] == unknown[index] ? '–' : '${bounds[index]}')],
              ),
          ],
        ),
      ),
    ),
  );
}

/// Liczba, która po zmianie raz rozbłyska i łagodnie gaśnie: widać, co nowego powiedziała odzywka.
class _Bound extends StatefulWidget {
  const _Bound(this.value);

  final String value;

  @override
  State<_Bound> createState() => _BoundState();
}

class _BoundState extends State<_Bound> with SingleTickerProviderStateMixin {
  late final _flash = AnimationController(vsync: this, duration: Motion.flash * 2, value: 1);

  @override
  void didUpdateWidget(_Bound old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !MediaQuery.disableAnimationsOf(context)) {
      _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (paper, ink) = (AppColors.paper(context), AppColors.ink(context));
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) {
        final calm = Curves.easeIn.transform(_flash.value);
        return ColoredBox(
          color: Color.lerp(ink, paper, calm)!,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s1),
            child: Text(widget.value, style: AppText.strong.copyWith(color: calm > 0.5 ? ink : paper)),
          ),
        );
      },
    );
  }
}
