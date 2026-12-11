# Dashboard Constants Quick Reference Guide

## 🎨 Quick Lookup

### Spacing & Padding
```dart
// Use for small gaps between elements
DashboardConstants.gapSmall        // 4.0
DashboardConstants.gapMedium       // 8.0
DashboardConstants.gapLarge        // 12.0
DashboardConstants.gapXLarge       // 16.0
DashboardConstants.gapXXLarge      // 24.0
DashboardConstants.gapXXXLarge     // 32.0

// Use for container padding
DashboardConstants.paddingSmall    // 8.0
DashboardConstants.paddingMedium   // 12.0
DashboardConstants.paddingLarge    // 16.0
DashboardConstants.paddingXLarge   // 20.0
DashboardConstants.paddingXXLarge  // 24.0
```

### Border Radius
```dart
// For small, subtle rounded corners
DashboardConstants.borderRadiusSmall     // 6.0

// For medium rounded corners (default choice)
DashboardConstants.borderRadiusMedium    // 12.0

// For larger, more prominent corners
DashboardConstants.borderRadiusLarge     // 14.0
DashboardConstants.borderRadiusXLarge    // 18.0
DashboardConstants.borderRadiusXXLarge   // 20.0
DashboardConstants.borderRadiusXXXLarge  // 24.0
```

### Font Sizes
```dart
// Small caption text
DashboardConstants.fontSizeSmall         // 11.0
DashboardConstants.fontSizeXSmall        // 12.0

// Body text
DashboardConstants.fontSizeNormal        // 13.0
DashboardConstants.fontSizeMedium        // 14.0
DashboardConstants.fontSizeLarge         // 15.0
DashboardConstants.fontSizeXLarge        // 16.0

// Headings
DashboardConstants.fontSizeXXLarge       // 18.0
DashboardConstants.fontSizeXXXLarge      // 20.0
DashboardConstants.fontSizeHuge          // 22.0
DashboardConstants.fontSizeTitle         // 24.0
DashboardConstants.fontSizeHeading       // 28.0
```

### Icon Sizes
```dart
// Small icons (14-16px)
DashboardConstants.iconSizeSmall         // 14.0
DashboardConstants.iconSizeMedium        // 16.0

// Medium icons (18-24px)
DashboardConstants.iconSizeLarge         // 18.0
DashboardConstants.iconSizeXLarge        // 20.0
DashboardConstants.iconSizeXXLarge       // 22.0
DashboardConstants.iconSizeXXXLarge      // 24.0
DashboardConstants.iconSizeLarge2        // 28.0

// Large decorative icons
DashboardConstants.iconSizeHuge          // 48.0
DashboardConstants.iconSizeXXXXLarge     // 56.0
```

### Opacity Levels
```dart
// Very transparent
DashboardConstants.opacityVeryLight           // 0.05
DashboardConstants.opacityLight               // 0.08

// Light transparency
DashboardConstants.opacityMediumLight         // 0.1
DashboardConstants.opacityMedium              // 0.15

// Medium transparency
DashboardConstants.opacityHeavy               // 0.2
DashboardConstants.opacityVeryHeavy           // 0.3
DashboardConstants.opacityAlmostOpaque        // 0.4

// More transparent
DashboardConstants.opacityHalf                // 0.5
DashboardConstants.opacitySemiTransparent     // 0.6

// Almost transparent
DashboardConstants.opacityAlmostTransparent   // 0.9
```

### Animation Durations
```dart
// Quick interactions
DashboardConstants.animationDurationFast      // 300ms

// Standard animations
DashboardConstants.animationDurationNormal    // 800ms

// Slow, smooth animations
DashboardConstants.animationDurationSlow      // 1200ms

// Delay between staggered items
DashboardConstants.animationDelayPerItem      // 100ms
```

### Responsive Breakpoints
```dart
DashboardConstants.responsiveMobileBreakpoint   // 600
DashboardConstants.responsiveTabletBreakpoint   // 900
DashboardConstants.responsiveDesktopBreakpoint  // 1200
DashboardConstants.desktopMaxWidth              // 1400
```

---

## 📐 Common Patterns

### Card/Container Styling
```dart
Container(
  padding: const EdgeInsets.all(DashboardConstants.paddingXLarge),
  decoration: BoxDecoration(
    color: isDark ? colorScheme.surface : Colors.white,
    borderRadius: BorderRadius.circular(DashboardConstants.borderRadiusXXLarge),
    boxShadow: [
      BoxShadow(
        color: AppColors.primaryBlue.withOpacity(DashboardConstants.opacityMediumLight),
        blurRadius: DashboardConstants.shadowBlurRadius,
        offset: const Offset(0, 6),
      ),
    ],
  ),
)
```

### Search Bar / Text Field
```dart
TextField(
  decoration: InputDecoration(
    prefixIcon: Padding(
      padding: const EdgeInsets.all(DashboardConstants.paddingMedium),
      child: Icon(Icons.search_rounded),
    ),
    hintStyle: TextStyle(
      fontSize: DashboardConstants.fontSizeMedium,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(DashboardConstants.borderRadiusXLarge),
    ),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: DashboardConstants.paddingXLarge,
      vertical: DashboardConstants.paddingXLarge,
    ),
  ),
)
```

### Button Styling
```dart
ElevatedButton(
  style: ElevatedButton.styleFrom(
    padding: const EdgeInsets.symmetric(
      horizontal: DashboardConstants.paddingXLarge,
      vertical: DashboardConstants.paddingLarge,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DashboardConstants.borderRadiusMedium),
    ),
  ),
  onPressed: () {},
  child: Text(
    'Button Text',
    style: TextStyle(fontSize: DashboardConstants.fontSizeMedium),
  ),
)
```

### Icon With Text
```dart
Row(
  children: [
    Icon(
      Icons.star_rounded,
      size: DashboardConstants.iconSizeXLarge,
    ),
    SizedBox(width: DashboardConstants.gapMedium),
    Text(
      'Rating',
      style: TextStyle(fontSize: DashboardConstants.fontSizeXLarge),
    ),
  ],
)
```

### Stat Card
```dart
Container(
  padding: EdgeInsets.all(DashboardConstants.statCardNormalPadding),
  decoration: BoxDecoration(
    color: color.withOpacity(DashboardConstants.opacityMediumLight),
    borderRadius: BorderRadius.circular(DashboardConstants.borderRadiusXXLarge),
    border: Border.all(
      color: color.withOpacity(0.3),
      width: DashboardConstants.borderWidthMedium,
    ),
  ),
  child: Column(
    children: [
      Icon(icon, color: color, size: DashboardConstants.iconSizeLarge2),
      SizedBox(height: DashboardConstants.gapXLarge),
      Text('Value', style: TextStyle(fontSize: DashboardConstants.fontSizeHeading)),
      Text('Label', style: TextStyle(fontSize: DashboardConstants.fontSizeNormal)),
    ],
  ),
)
```

---

## 🎯 When to Use What

### For Component Padding
- Inner content: Use `paddingXLarge` (20)
- Compact components: Use `paddingMedium` (12)
- Tight spacing: Use `paddingSmall` (8)

### For Gap Sizes
- Between elements: Use `gapLarge` (12)
- Tight spacing: Use `gapSmall` (4)
- Breathing room: Use `gapXLarge` (16)

### For Border Radius
- Subtle: Use `borderRadiusSmall` (6)
- Standard: Use `borderRadiusMedium` (12)
- Cards: Use `borderRadiusXXLarge` (20)
- Chip-like: Use `borderRadiusLarge` (14)

### For Font Sizes
- Captions: Use `fontSizeSmall` (11)
- Body text: Use `fontSizeMedium` (14)
- Headers: Use `fontSizeXXXLarge` (20)
- Titles: Use `fontSizeTitle` (24)

### For Opacity
- Subtle hover: Use `opacityLight` (0.08)
- UI elements: Use `opacityMediumLight` (0.1)
- Backgrounds: Use `opacityMedium` (0.15)
- Strong overlay: Use `opacityVeryHeavy` (0.3)

---

## 🔧 Debugging Tips

### To find all usages of a constant:
```bash
# In your IDE, use Find in Files:
DashboardConstants.paddingXLarge
```

### To update a value globally:
1. Open `dashboard_constants.dart`
2. Find the constant
3. Update the value
4. All components using it auto-update!

### To add a new constant:
```dart
// In dashboard_constants.dart
static const double newSpacing = 36.0;

// Then use it everywhere:
SizedBox(height: DashboardConstants.newSpacing)
```

---

## 📚 Related Documentation

- See `dashboard_constants.dart` for complete constant definitions
- See `DASHBOARD_OPTIMIZATION_REPORT.md` for full optimization details
- See `teacher_dashboard_screen.dart` for implementation examples

---

## ✅ Best Practices

1. **Always use constants** - Never hardcode padding, margin, or font sizes
2. **Prefer the closest match** - If exact value doesn't exist, pick closest
3. **Consistency** - Use same constant across similar components
4. **Readability** - Constant names should be self-documenting
5. **Comments** - Add TODO if implementing feature not in constants

---

## 🚀 Quick Copy-Paste Examples

### Centered Column with Padding
```dart
Padding(
  padding: const EdgeInsets.all(DashboardConstants.paddingXXLarge),
  child: Center(
    child: Column(...),
  ),
)
```

### Rounded Container with Shadow
```dart
Container(
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(DashboardConstants.borderRadiusXXLarge),
    boxShadow: [
      BoxShadow(
        blurRadius: DashboardConstants.shadowBlurRadius,
      ),
    ],
  ),
)
```

### Responsive Text
```dart
Text(
  'Title',
  style: TextStyle(
    fontSize: isLarge ? DashboardConstants.fontSizeHuge : DashboardConstants.fontSizeXLarge,
    fontWeight: FontWeight.bold,
  ),
)
```

Happy coding! 🎉

