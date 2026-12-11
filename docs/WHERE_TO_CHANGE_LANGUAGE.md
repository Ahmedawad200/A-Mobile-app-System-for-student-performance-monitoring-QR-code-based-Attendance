# 🌍 WHERE TO CHANGE LANGUAGE - Complete Guide

## ✅ LANGUAGE SWITCHING LOCATIONS

Your users can change the language from multiple places in your app. Here are all the options:

---

## 📍 OPTION 1: Settings Screen (RECOMMENDED)

This is the most common and recommended location. Add to your settings/preferences screen.

### Location: Settings Screen
```
Menu → Settings → Language
```

### Implementation Code:

```dart
import 'package:provider/provider.dart';
import 'package:qra/shared/providers/language_provider.dart';
import 'package:qra/l10n/app_localizations.dart';

class SettingsScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.get('settings')),
      ),
      body: ListView(
        children: [
          // ... other settings
          
          // ✅ LANGUAGE SELECTION
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              AppLocalizations.get('language'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          
          // English Option
          Consumer<LanguageProvider>(
            builder: (context, languageProvider, _) {
              return ListTile(
                title: const Text('English'),
                leading: Radio<String>(
                  value: 'en',
                  groupValue: languageProvider.currentLanguage,
                  onChanged: (value) {
                    if (value != null) {
                      languageProvider.changeLanguage('en');
                    }
                  },
                ),
                onTap: () => languageProvider.changeLanguage('en'),
              );
            },
          ),
          
          // Arabic Option
          Consumer<LanguageProvider>(
            builder: (context, languageProvider, _) {
              return ListTile(
                title: const Text('العربية'),
                leading: Radio<String>(
                  value: 'ar',
                  groupValue: languageProvider.currentLanguage,
                  onChanged: (value) {
                    if (value != null) {
                      languageProvider.changeLanguage('ar');
                    }
                  },
                ),
                onTap: () => languageProvider.changeLanguage('ar'),
              );
            },
          ),
          
          // ... other settings
        ],
      ),
    );
  }
}
```

---

## 📍 OPTION 2: Bottom Sheet (User-Friendly)

A modern popup that appears when tapped. Great for quick access.

### Location: Anywhere in the app
```
User taps language icon → Bottom sheet appears
```

### Implementation Code:

```dart
// ✅ Add this button to your AppBar or navigation
IconButton(
  icon: const Icon(Icons.language),
  onPressed: () => _showLanguageBottomSheet(context),
),

// ✅ Create this method
void _showLanguageBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    builder: (BuildContext context) {
      return Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Text(
                AppLocalizations.get('selectLanguage'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            
            // English Option
            Consumer<LanguageProvider>(
              builder: (context, languageProvider, _) {
                return ListTile(
                  leading: Radio<String>(
                    value: 'en',
                    groupValue: languageProvider.currentLanguage,
                    onChanged: (value) {
                      languageProvider.changeLanguage('en');
                      Navigator.pop(context);
                    },
                  ),
                  title: const Text('English'),
                  trailing: languageProvider.isEnglish 
                      ? const Icon(Icons.check, color: Colors.green)
                      : null,
                );
              },
            ),
            
            // Arabic Option
            Consumer<LanguageProvider>(
              builder: (context, languageProvider, _) {
                return ListTile(
                  leading: Radio<String>(
                    value: 'ar',
                    groupValue: languageProvider.currentLanguage,
                    onChanged: (value) {
                      languageProvider.changeLanguage('ar');
                      Navigator.pop(context);
                    },
                  ),
                  title: const Text('العربية'),
                  trailing: languageProvider.isArabic 
                      ? const Icon(Icons.check, color: Colors.green)
                      : null,
                );
              },
            ),
          ],
        ),
      );
    },
  );
}
```

---

## 📍 OPTION 3: Dropdown Menu (Compact)

Perfect for AppBar or toolbar.

### Location: AppBar or Top Right
```
Menu icon → Select language
```

### Implementation Code:

```dart
// ✅ Add to AppBar
actions: [
  Consumer<LanguageProvider>(
    builder: (context, languageProvider, _) {
      return PopupMenuButton<String>(
        itemBuilder: (BuildContext context) => [
          PopupMenuItem<String>(
            value: 'en',
            child: Row(
              children: [
                const Text('English'),
                if (languageProvider.isEnglish)
                  const SizedBox(width: 8),
                if (languageProvider.isEnglish)
                  const Icon(Icons.check, color: Colors.green),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'ar',
            child: Row(
              children: [
                const Text('العربية'),
                if (languageProvider.isArabic)
                  const SizedBox(width: 8),
                if (languageProvider.isArabic)
                  const Icon(Icons.check, color: Colors.green),
              ],
            ),
          ),
        ],
        onSelected: (String language) {
          languageProvider.changeLanguage(language);
        },
        child: const Padding(
          padding: EdgeInsets.all(8),
          child: Icon(Icons.language),
        ),
      );
    },
  ),
],
```

---

## 📍 OPTION 4: Dialog (Modal Selection)

A classic dialog popup for language selection.

### Location: Settings or Welcome Screen
```
User taps button → Dialog opens
```

### Implementation Code:

```dart
// ✅ Add button to trigger dialog
ElevatedButton.icon(
  icon: const Icon(Icons.language),
  label: Text(AppLocalizations.get('changeLanguage')),
  onPressed: () => _showLanguageDialog(context),
),

// ✅ Create this method
void _showLanguageDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: Text(AppLocalizations.get('selectLanguage')),
        content: Consumer<LanguageProvider>(
          builder: (context, languageProvider, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // English
                RadioListTile<String>(
                  title: const Text('English'),
                  value: 'en',
                  groupValue: languageProvider.currentLanguage,
                  onChanged: (value) {
                    if (value != null) {
                      languageProvider.changeLanguage('en');
                      Navigator.pop(context);
                    }
                  },
                ),
                // Arabic
                RadioListTile<String>(
                  title: const Text('العربية'),
                  value: 'ar',
                  groupValue: languageProvider.currentLanguage,
                  onChanged: (value) {
                    if (value != null) {
                      languageProvider.changeLanguage('ar');
                      Navigator.pop(context);
                    }
                  },
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.get('cancel')),
          ),
        ],
      );
    },
  );
}
```

---

## 📍 OPTION 5: Toggle Button (Quick Access)

A simple button in the AppBar for quick language switching.

### Location: AppBar (Right side)
```
User taps button → Language toggles instantly
```

### Implementation Code:

```dart
// ✅ Add to AppBar actions
actions: [
  Consumer<LanguageProvider>(
    builder: (context, languageProvider, _) {
      return Tooltip(
        message: languageProvider.isArabic ? 'English' : 'العربية',
        child: IconButton(
          icon: Text(
            languageProvider.isArabic ? '🇬🇧' : '🇸🇦',
            style: const TextStyle(fontSize: 20),
          ),
          onPressed: () {
            final newLanguage = languageProvider.isArabic ? 'en' : 'ar';
            languageProvider.changeLanguage(newLanguage);
          },
        ),
      );
    },
  ),
],
```

---

## 📍 OPTION 6: Welcome Screen (First Time)

Let users choose language when they first open the app.

### Location: Login/Welcome Screen
```
User opens app → Select language → Continue
```

### Implementation Code:

```dart
import 'package:provider/provider.dart';
import 'package:qra/shared/providers/language_provider.dart';

class WelcomeScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo
            const Icon(Icons.language, size: 80),
            const SizedBox(height: 40),
            
            // Title
            Text(
              'Select Language',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 40),
            
            // English Button
            Consumer<LanguageProvider>(
              builder: (context, languageProvider, _) {
                return ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 60, vertical: 16),
                  ),
                  onPressed: () {
                    languageProvider.changeLanguage('en');
                    // Navigate to next screen
                    Navigator.pushReplacementNamed(context, '/home');
                  },
                  child: const Text('English'),
                );
              },
            ),
            const SizedBox(height: 16),
            
            // Arabic Button
            Consumer<LanguageProvider>(
              builder: (context, languageProvider, _) {
                return ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 60, vertical: 16),
                  ),
                  onPressed: () {
                    languageProvider.changeLanguage('ar');
                    // Navigate to next screen
                    Navigator.pushReplacementNamed(context, '/home');
                  },
                  child: const Text('العربية'),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
```

---

## 📍 OPTION 7: Drawer Menu (Navigation)

Add language switching to your app drawer/sidebar.

### Location: Navigation Drawer
```
Menu → Language selection
```

### Implementation Code:

```dart
// ✅ In your Drawer widget
Drawer(
  child: ListView(
    children: [
      // Drawer header
      DrawerHeader(
        child: Text(AppLocalizations.get('appTitle')),
      ),
      
      // ... other menu items
      
      // ✅ Language Section
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          AppLocalizations.get('selectLanguage'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      
      // English
      Consumer<LanguageProvider>(
        builder: (context, languageProvider, _) {
          return ListTile(
            title: const Text('English'),
            leading: Radio<String>(
              value: 'en',
              groupValue: languageProvider.currentLanguage,
              onChanged: (value) {
                languageProvider.changeLanguage('en');
              },
            ),
          );
        },
      ),
      
      // Arabic
      Consumer<LanguageProvider>(
        builder: (context, languageProvider, _) {
          return ListTile(
            title: const Text('العربية'),
            leading: Radio<String>(
              value: 'ar',
              groupValue: languageProvider.currentLanguage,
              onChanged: (value) {
                languageProvider.changeLanguage('ar');
              },
            ),
          );
        },
      ),
    ],
  ),
)
```

---

## 🎯 RECOMMENDED IMPLEMENTATION

For best user experience, I recommend:

### Primary Location: Settings Screen
```
StudentDashboard → Settings → Language
```

### Secondary Location: AppBar Quick Access
```
Any screen → AppBar language icon → Bottom sheet
```

---

## 🔧 HOW TO IMPLEMENT (Step by Step)

### Step 1: Find Your Settings Screen
Locate where your settings are in the app:
```
Search for: "settings", "preferences", "configuration"
File: Usually in screens/settings_screen.dart or similar
```

### Step 2: Add Language Section
Add to your settings ListView:
```dart
// Copy Option 1 code above into your settings screen
```

### Step 3: Test It
```dart
// Run the app
flutter run

// Tap Settings → Language
// Select Arabic
// Entire app changes to Arabic! ✅
```

---

## ✅ VERIFICATION CHECKLIST

After adding language switching, verify:

- [ ] English option appears in settings
- [ ] Arabic option appears in settings
- [ ] Tapping English switches to English
- [ ] Tapping Arabic switches to Arabic
- [ ] All text updates immediately
- [ ] Layout reverses for Arabic (RTL)
- [ ] Language persists after app restart
- [ ] Dark mode works with both languages
- [ ] Light mode works with both languages
- [ ] No errors in console

---

## 📍 LOCATION COMPARISON

| Location | Best For | Ease | Access |
|----------|----------|------|--------|
| Settings | Standard | Easy | 2-3 taps |
| Bottom Sheet | Quick access | Easy | 1 tap |
| AppBar | Always visible | Medium | 1 tap |
| Dialog | Modal | Easy | 1 tap |
| Toggle | Super quick | Hard | 1 tap |
| Welcome | First time | Medium | Immediate |
| Drawer | Navigation | Easy | 1-2 taps |

---

## 🎯 MY RECOMMENDATION

### For Your App - Settings Screen

1. Open your settings screen file
2. Add the code from **OPTION 1** above
3. Run and test
4. Done! ✅

**This is the most standard and user-friendly approach.**

---

**Choose any location from above and let me know if you need help implementing it!**

