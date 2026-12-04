/// The way into the recap, on For You.
library;

import 'package:flutter/material.dart';

import '../../services/recap/recap.dart';
import '../../Themes/app_fonts.dart';
import '../../themes/ember.dart';
import 'recap_bars.dart';

class RecapCard extends StatelessWidget {
  const RecapCard({super.key, required this.recap, required this.onTap});

  final Recap recap;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          Ember.gutter, 0, Ember.gutter, Ember.shelfGap),
      child: Material(
        color: Ember.accent,
        borderRadius: BorderRadius.circular(Ember.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Scaled rather than wrapped on a narrow screen.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Your ${recap.year} Recap',
                    style: AppFonts.displayStyle(
                      fontSize: 26,
                      color: Ember.ground,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'See your top songs and artists',
                  style: TextStyle(
                    color: Ember.ground.withValues(alpha: 0.75),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),
                // The hours of the day this year's listening fell in.
                SizedBox(
                  width: double.infinity,
                  height: 36,
                  child: RecapBars(values: recap.hourMs, color: Ember.ground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
