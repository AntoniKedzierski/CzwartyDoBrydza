import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'palette.dart';

const _s = 'fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"';

/// Ikonki aplikacji: te same rysunki co w `components/icons.tsx` (24 px, `currentColor`, kreska 2.2). Żadnych emoji.
enum AppIcon {
  users(
    '<path d="M15.5 20.5v-1.6a3.6 3.6 0 0 0-3.6-3.6H6.6A3.6 3.6 0 0 0 3 18.9v1.6" $_s/><circle cx="9.25" cy="7.75" r="3.75" $_s/><path d="M21 20.5v-1.6a3.6 3.6 0 0 0-2.7-3.48" $_s/><path d="M15.75 4.25a3.75 3.75 0 0 1 0 7" $_s/>',
  ),
  user('<path d="M19 20.5v-1.75A3.75 3.75 0 0 0 15.25 15h-6.5A3.75 3.75 0 0 0 5 18.75v1.75" $_s/><circle cx="12" cy="7.75" r="3.75" $_s/>'),
  bot(
    '<rect x="3.5" y="8.5" width="17" height="11" rx="3" $_s/><path d="M12 5.5v3" $_s/><circle cx="12" cy="4" r="1.4" $_s/><path d="M9 13v1.5M15 13v1.5" $_s/>',
  ),
  layers('<path d="m12 3.5 8.5 4.25L12 12 3.5 7.75 12 3.5Z" $_s/><path d="m3.5 12.25 8.5 4.25 8.5-4.25" $_s/><path d="m3.5 16.5 8.5 4.25 8.5-4.25" $_s/>'),
  logOut('<path d="M9.5 20.5h-4a2 2 0 0 1-2-2v-13a2 2 0 0 1 2-2h4" $_s/><path d="m15.5 16.5 4.5-4.5-4.5-4.5" $_s/><path d="M20 12H9" $_s/>'),
  play('<path d="M8 5.5 18.5 12 8 18.5V5.5Z" $_s/>'),
  check('<path d="m4.5 12.5 5 5 10-11" $_s/>'),
  save('<path d="M4.5 6.5A2 2 0 0 1 6.5 4.5h9l4 4v9a2 2 0 0 1-2 2h-11a2 2 0 0 1-2-2z" $_s/><path d="M8.5 4.5v5h6v-5" $_s/><path d="M8 19.5v-5h8v5" $_s/>'),
  menu('<path d="M4 7h16M4 12h16M4 17h16" $_s/>'),
  help('<circle cx="12" cy="12" r="9" $_s/><path d="M9.4 9.3a2.7 2.7 0 1 1 3.4 2.6c-.6.2-1 .8-1 1.4v.5" $_s/><path d="M11.9 17.1h.01" $_s/>'),
  logIn('<path d="M14.5 3.5h4a2 2 0 0 1 2 2v13a2 2 0 0 1-2 2h-4" $_s/><path d="m9.5 16.5 4.5-4.5-4.5-4.5" $_s/><path d="M14 12H3" $_s/>'),
  key('<circle cx="8" cy="16" r="3.75" $_s/><path d="m10.75 13.25 8-8" $_s/><path d="m16.5 7.5 2.25 2.25" $_s/><path d="m19 5 2 2" $_s/>'),
  cards(
    '<rect x="3.6" y="6.4" width="9.2" height="13.2" rx="2.2" transform="rotate(-20 8.2 13)" $_s/><rect x="11.2" y="6.4" width="9.2" height="13.2" rx="2.2" transform="rotate(20 15.8 13)" $_s/><rect x="7.4" y="4.6" width="9.2" height="15" rx="2.2" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" fill="currentColor"/>',
  ),
  settings(
    '<path d="M5 7.5h14M5 16.5h14" $_s/><circle cx="9.5" cy="7.5" r="2.4" stroke="currentColor" stroke-width="2.2" fill="currentColor"/><circle cx="15.5" cy="16.5" r="2.4" stroke="currentColor" stroke-width="2.2" fill="currentColor"/>',
  ),
  filter('<path d="M3.5 4.5h17l-6.6 7.8v6.2l-3.8 1.9v-8.1L3.5 4.5Z" $_s/>'),
  sort('<path d="M4 6.5h15M4 12h10M4 17.5h5" $_s/>'),
  close('<path d="m6.5 6.5 11 11M17.5 6.5l-11 11" $_s/>'),
  search('<circle cx="11" cy="11" r="6.5" $_s/><path d="m15.8 15.8 4.7 4.7" $_s/>'),
  plus('<path d="M12 5.5v13M5.5 12h13" $_s/>'),
  trash('<path d="M4.5 6.8h15M9.5 6.8V4.5h5v2.3M10 11v6M14 11v6" $_s/><path d="M6.6 6.8 7.6 19a1.6 1.6 0 0 0 1.6 1.5h5.6A1.6 1.6 0 0 0 16.4 19l1-12.2" $_s/>'),
  pencil('<path d="M4.5 19.5h3.2L18.6 8.6a2.2 2.2 0 0 0-3.2-3.2L4.5 16.3z" $_s/><path d="M14.2 6.6l3.2 3.2" $_s/>'),
  share(
    '<circle cx="17.5" cy="5.8" r="2.8" $_s/><circle cx="6.5" cy="12" r="2.8" $_s/><circle cx="17.5" cy="18.2" r="2.8" $_s/><path d="m9 10.6 6-3.4M9 13.4l6 3.4" $_s/>',
  ),
  branch(
    '<path d="M6.5 4.5v9a3 3 0 0 0 3 3h8" $_s/><path d="M14 13l3.5 3.5L14 20" $_s/><circle cx="6.5" cy="4.5" r="1.8" stroke="currentColor" stroke-width="2.2" fill="currentColor"/>',
  ),
  arrowUp('<path d="M12 19.5v-15M5.5 11 12 4.5 18.5 11" $_s/>'),
  arrowDown('<path d="M12 4.5v15M5.5 13 12 19.5 18.5 13" $_s/>'),
  back('<path d="M19.5 12h-15M11 5.5 4.5 12 11 18.5" $_s/>'),
  download('<path d="M12 4v11M7.5 10.5 12 15l4.5-4.5" $_s/><path d="M4.5 17.5v1.2a1.8 1.8 0 0 0 1.8 1.8h11.4a1.8 1.8 0 0 0 1.8-1.8v-1.2" $_s/>'),
  upload('<path d="M12 15.5v-11M7.5 9 12 4.5 16.5 9" $_s/><path d="M4.5 17.5v1.2a1.8 1.8 0 0 0 1.8 1.8h11.4a1.8 1.8 0 0 0 1.8-1.8v-1.2" $_s/>'),
  broom('<path d="M14.5 4.5 19 9M16.5 6.5 8 15l-3.5 4.5L9 16z" $_s/><path d="M9.5 13.5 11 15" $_s/>'),
  repeat(
    '<path d="M4 11.5a7.5 7.5 0 0 1 12.8-5.3L20 9.3" $_s/><path d="M20 4.5v4.8h-4.8" $_s/><path d="M20 12.5a7.5 7.5 0 0 1-12.8 5.3L4 14.7" $_s/><path d="M4 19.5v-4.8h4.8" $_s/>',
  ),
  split('<rect x="3" y="4.5" width="18" height="15" rx="2.5" $_s/><path d="M13.5 4.5v15" $_s/>'),
  arrowRight('<path d="M4.5 12h15M13 5.5 19.5 12 13 18.5" $_s/>'),
  chevron('<path d="m9 5.5 6.5 6.5L9 18.5" $_s/>'),
  server(
    '<rect x="3.5" y="4" width="17" height="7" rx="2" $_s/><rect x="3.5" y="13" width="17" height="7" rx="2" $_s/><path d="M7.5 7.5h.01M7.5 16.5h.01" $_s/>',
  ),
  home('<path d="M4 11.5 12 4.5l8 7" $_s/><path d="M6.5 9.8v9.7h11V9.8" $_s/><path d="M10.2 19.5v-5h3.6v5" $_s/>'),
  text('<path d="M5 6.5h14M5 12h14M5 17.5h9" $_s/>'),
  gear(
    '<path d="M10.37 5.61L10.43 2.83L13.57 2.83L13.63 5.61L15.37 6.32L17.37 4.41L19.59 6.63L17.68 8.63L18.39 10.37L21.17 10.43L21.17 13.57L18.39 13.63L17.68 15.37L19.59 17.37L17.37 19.59L15.37 17.68L13.63 18.39L13.57 21.17L10.43 21.17L10.37 18.39L8.63 17.68L6.63 19.59L4.41 17.37L6.32 15.37L5.61 13.63L2.83 13.57L2.83 10.43L5.61 10.37L6.32 8.63L4.41 6.63L6.63 4.41L8.63 6.32Z" $_s/><circle cx="12" cy="12" r="2.8" $_s/>',
  ),
  camera(
    '<path d="M3.5 9a2 2 0 0 1 2-2h2.3l1.6-2.5h5.2L16.2 7h2.3a2 2 0 0 1 2 2v8.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z" $_s/><circle cx="12" cy="13" r="3.4" $_s/>',
  ),
  history('<path d="M4 12a8 8 0 1 0 2.6-5.9L4 8.5" $_s/><path d="M4 4v4.5h4.5" $_s/><path d="M12 8v4.3l3 1.8" $_s/>'),
  target('<circle cx="12" cy="12" r="8.5" $_s/><circle cx="12" cy="12" r="4.6" $_s/><circle cx="12" cy="12" r="1.2" fill="currentColor"/>'),
  swap('<path d="M3.5 12.5L12.5 3.5M6 3.5h6.5v6.5" $_s/><path d="M20.5 11.5l-9 9M18 20.5h-6.5v-6.5" $_s/>'),
  userPlus(
    '<path d="M16 20.5v-1.75A3.75 3.75 0 0 0 12.25 15h-5.5A3.75 3.75 0 0 0 3 18.75v1.75" $_s/><circle cx="9.5" cy="7.75" r="3.75" $_s/><path d="M19 8v6M16 11h6" $_s/>',
  ),
  speech(
    '<path d="M20.5 11.2c0 3.9-3.8 7-8.5 7-1.1 0-2.2-.2-3.2-.5L4.5 20l1-3.9c-1.3-1.3-2-3-2-4.9 0-3.9 3.8-7 8.5-7s8.5 3.1 8.5 7z" $_s/><path d="M8.5 11.2h7" $_s/>',
  ),
  trophy(
    '<path d="M7.5 4.5h9v5.2a4.5 4.5 0 0 1-9 0z" $_s/><path d="M7.5 6H4.3c0 3 1 4.8 3.6 5.2M16.5 6h3.2c0 3-1 4.8-3.6 5.2" $_s/><path d="M12 14.2v3.3M8.5 19.8h7M9.8 19.8c0-1.3.9-2.3 2.2-2.3s2.2 1 2.2 2.3" $_s/>',
  );

  const AppIcon(this.body);

  final String body;

  String get svg => '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$body</svg>';
}

class AppIconView extends StatelessWidget {
  const AppIconView(this.icon, {super.key, this.size = 18, this.color});

  final AppIcon icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? Colors.white;

    // Ikonka obok słowa jest ozdobą: nazwę niesie przycisk, w którym stoi.
    return ExcludeSemantics(
      child: SvgPicture.string(
        icon.svg,
        width: size,
        height: size,
        theme: SvgTheme(currentColor: tint),
      ),
    );
  }
}

/// Logo aplikacji - ten sam rysunek co `public/images/logo.svg` klienta webowego, w kolorach palety.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/images/logo.svg', width: size, height: size, colorMapper: _LogoColors(activePalette.value.logo));
}

/// Podmienia kolory zapisane w pliku logo na kolory aktywnej palety.
class _LogoColors extends ColorMapper {
  const _LogoColors(this.colors);

  final List<Color> colors;

  @override
  Color substitute(String? id, String elementName, String attributeName, Color color) {
    final index = palettes.first.logo.indexOf(color);
    return index < 0 ? color : colors[index];
  }

  @override
  bool operator ==(Object other) => other is _LogoColors && other.colors == colors;

  @override
  int get hashCode => colors.hashCode;
}
