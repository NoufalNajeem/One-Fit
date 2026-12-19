---
name: flutter-motion-ui
description: >-
  Implements Fit One's Material 3 energetic orange design system, custom progress rings,
  animated water bottle fill, fl_chart analytics, and micro-interactions. Use when
  creating or polishing UI screens, widgets, charts, and animations.
---

# Fit One — Motion & Material 3 UI System

## Visual Tokens
- **Primary Accent**: Energetic Orange (`#FF6B2C`), gradient highlight (`#FF8F50` -> `#FF5722`)
- **Semantic Accents**: Hydration Cyan (`#2EC4B6`), Step Emerald (`#22C55E`), Macro Protein (`#FF6B2C`), Carbs (`#3B82F6`), Fat (`#F59E0B`)
- **Dark Surfaces**: `#0D0F14` background, `#161A22` card surface, `#1F2530` elevated surface
- **Light Surfaces**: `#F7F8FA` background, `#FFFFFF` card surface, `#EEF1F6` subtle container

## Animation & Layout Rules
1. Prefer visual progress rings, bars, and water-level wave animations over plain text numbers.
2. Use `flutter_staggered_animations` (`AnimationConfiguration.staggeredList`) for dashboard and list card reveals.
3. Use `flutter_animate` for subtle button press scale, badge pulse, and card entrance transitions.
4. Trigger `confetti` (`ConfettiWidget`) when the user reaches 100% of their daily step or water goal.
5. Keep iconography strictly from `lucide_icons_flutter` for visual consistency across all 5 navigation tabs.

## See also
Full token setup, contrast rules and screen blueprints: `fit-one-design-system`. Animation recipes, timing tokens, reduced motion and testing: `fit-one-motion-choreography`.
