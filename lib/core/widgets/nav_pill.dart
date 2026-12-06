import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'p_icon.dart';
import 'sky.dart';
import '../motion/motion.dart';

class NavTab {
  const NavTab(this.label, this.icon);
  final String label;
  final PIcons icon;
}

const navTabs = [
  NavTab('Today', PIcons.home),
  NavTab('Tasks', PIcons.tasks),
  NavTab('Focus', PIcons.timer),
  NavTab('Insights', PIcons.chart),
  NavTab('Me', PIcons.me),
];

/// Floating glass pill nav (Figma 3536:3185). Selected tab = navy pill with icon + label.
class NavPill extends StatelessWidget {
  const NavPill({super.key, required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  // The pill has a fixed height and five tabs: cap label growth at 1.1× (each tab also has a
  // semantics label), so large system text never pushes the pill off-screen.
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Glass(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Only the selected tab is flexible: the others keep their icon size and it takes
                // the rest, so while one label folds and the next unfolds the new label clips
                // for a frame instead of overflowing the pill.
                for (var i = 0; i < navTabs.length; i++)
                  if (i == index)
                    Flexible(child: _Tab(tab: navTabs[i], selected: true, onTap: () => onSelect(i)))
                  else
                    _Tab(tab: navTabs[i], selected: false, onTap: () => onSelect(i)),
              ],
            ),
          ),
        ),
      );
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.selected, required this.onTap});

  final NavTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final body = AnimatedContainer(
      duration: PMotion.state,
      curve: Curves.easeOutCubic,
      padding: selected ? const EdgeInsets.fromLTRB(14, 12, 16, 12) : const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: selected ? PColors.navy : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
      ),
      // The label unfolds instead of popping, so the pill glides between tabs.
      child: AnimatedSize(
        duration: PMotionX.reduced(context) ? Duration.zero : PMotion.state + const Duration(milliseconds: 60),
        curve: PEase.out,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PIcon(tab.icon, bold: selected, color: selected ? PColors.onNight : PColors.ink),
            if (selected) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tab.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: PText.bodyStrong.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: PColors.onNight),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Tooltip(
        message: selected ? '' : tab.label,
        child: InkWell(borderRadius: BorderRadius.circular(24), onTap: onTap, child: body),
      ),
    );
  }
}
