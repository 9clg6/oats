import 'package:core_domain/domain/entities/session.entity.dart';
import 'package:core_presentation/core_presentation.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_transcript/core/providers/services/live_coach.service.provider.dart';
import 'package:ici_transcript/features/home/presentation/screens/home/home.screen.dart';
import 'package:ici_transcript/features/live_transcription/presentation/screens/live/live_transcription.screen.dart';
import 'package:ici_transcript/features/live_transcription/presentation/screens/live/live_transcription.state.dart';
import 'package:ici_transcript/features/live_transcription/presentation/screens/live/live_transcription.view_model.dart';
import 'package:ici_transcript/generated/translations/locale_keys.g.dart';
import 'package:ici_transcript/presentation/app.dart';

import '../../helpers/fake_data.dart';
import '../../helpers/fake_view_models.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/settings_fakes.dart';

/// Direct factice qu'on peut aussi arrêter : rend la note `point`.
class _StoppableLive extends FakeLiveTranscriptionViewModel {
  @override
  Future<String?> stopSession() async {
    state = state.copyWith(isRecording: false, isPaused: false);
    return 'point';
  }
}

class _Fakes extends AppFakes {
  _Fakes({super.sessions}) : super(ollama: kOllamaReady);

  @override
  // ignore: overridden_fields
  final FakeLiveTranscriptionViewModel live = _StoppableLive();
}

/// Barre d'options d'enregistrement sur l'accueil.
///
/// Signalé : « après une réunion, une fois parti, je n'ai plus la barre avec
/// les interrupteurs du coach anglais, etc. ».
///
/// Besoin : sans enregistrement en cours, l'accueil montre les options que
/// l'écran du direct montre à l'arrêt (coach anglais, coach en direct,
/// interlocuteurs, traduction et ses langues), à régler avant « Nouvelle
/// note ». Pendant un enregistrement ou une pause, les trois premières n'y
/// sont pas : elles ne servent qu'au démarrage.
void main() {
  setUp(resetPrefs);

  const List<String> startOnly = <String>[
    LocaleKeys.transcription_live_coach_option,
    LocaleKeys.coach_live_option,
    LocaleKeys.transcription_live_speakers_option,
  ];
  const List<String> all = <String>[
    ...startOnly,
    LocaleKeys.transcription_live_translation_option,
  ];

  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day, 9);
  final List<SessionEntity> sessions = <SessionEntity>[
    FakeData.createSession(
      id: 'point',
      title: 'Point équipe',
      createdAt: today,
      updatedAt: today,
    ),
  ];

  final Finder home = find.byType(HomeScreen);
  final Finder liveScreen = find.byType(LiveTranscriptionScreen);

  /// Libellé dans [page] : la barre latérale dit aussi « Coach anglais ».
  Finder option(String key, Finder page) =>
      find.descendant(of: page, matching: find.text(key.tr()));

  /// Interrupteur de l'option : le plus proche à droite, sur la même ligne.
  Finder switchOf(WidgetTester tester, String key, Finder page) {
    expect(option(key, page), findsOneWidget, reason: 'libellé $key');
    final Rect label = tester.getRect(option(key, page));
    final List<Element> right =
        find
            .descendant(of: page, matching: find.byType(OatsSwitch))
            .evaluate()
            .where((Element e) {
              final Rect r = tester.getRect(find.byWidget(e.widget));
              return r.left >= label.right &&
                  r.top < label.center.dy &&
                  r.bottom > label.center.dy;
            })
            .toList()
          ..sort(
            (Element a, Element b) => tester
                .getRect(find.byWidget(a.widget))
                .left
                .compareTo(tester.getRect(find.byWidget(b.widget)).left),
          );
    expect(right, isNotEmpty, reason: 'interrupteur $key');
    return find.byWidget(right.first.widget);
  }

  OatsSwitch switchWidget(WidgetTester tester, String key, Finder page) =>
      tester.widget<OatsSwitch>(switchOf(tester, key, page));

  void expectAllOptions(WidgetTester tester, Finder page) {
    final Set<Widget> switches = <Widget>{
      for (final String key in all) switchWidget(tester, key, page),
    };
    expect(switches, hasLength(4), reason: 'un interrupteur par option');
  }

  Future<_Fakes> pumpApp(
    WidgetTester tester, {
    bool liveCoachAvailable = true,
    Size size = const Size(1280, 800),
  }) async {
    final _Fakes f = _Fakes(sessions: sessions);
    await pumpLocalized(
      tester,
      const RootAppWidget(),
      withMaterialApp: false,
      settle: false,
      size: size,
      overrides: <Override>[
        ...f.overrides,
        liveCoachAvailableProvider.overrideWith(
          (Ref ref) async => liveCoachAvailable,
        ),
      ],
    );
    await settle(tester);
    expect(home, findsOneWidget);
    return f;
  }

  LiveTranscriptionState live(WidgetTester tester) =>
      ProviderScope.containerOf(
        tester.element(find.byType(RootAppWidget)),
      ).read(liveTranscriptionViewModelProvider);

  Future<void> tapNewNote(WidgetTester tester) async {
    await tester.tap(find.text('home.new_note'.tr()).hitTestable().first);
    await settle(tester);
  }

  group('accueil, sans enregistrement', () {
    testWidgets('montre les quatre interrupteurs et les langues', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);

      expectAllOptions(tester, home);
      for (final String lang in <String>['EN', 'FR']) {
        expect(
          find.descendant(of: home, matching: find.text(lang)).hitTestable(),
          findsOneWidget,
          reason: lang,
        );
      }
    });

    testWidgets('coach anglais activé : la note suivante démarre avec', (
      WidgetTester tester,
    ) async {
      final _Fakes f = await pumpApp(tester);
      const String coach = LocaleKeys.transcription_live_coach_option;
      expect(switchWidget(tester, coach, home).value, isFalse);

      await tester.tap(switchOf(tester, coach, home));
      await settle(tester);

      expect(switchWidget(tester, coach, home).value, isTrue);
      expect(live(tester).isCoachEnabled, isTrue);

      await tapNewNote(tester);
      expect(f.live.startCalls, 1);
      expect(live(tester).isRecording, isTrue);
      expect(live(tester).isCoachEnabled, isTrue);
    });

    testWidgets('coach en direct et interlocuteurs basculent aussi, chacun le '
        'sien', (WidgetTester tester) async {
      await pumpApp(tester);

      await tester.tap(switchOf(tester, LocaleKeys.coach_live_option, home));
      await settle(tester);
      expect(live(tester).isLiveCoachEnabled, isTrue);
      expect(live(tester).isLiveSpeakersEnabled, isTrue);

      await tester.tap(
        switchOf(tester, LocaleKeys.transcription_live_speakers_option, home),
      );
      await settle(tester);
      expect(live(tester).isLiveSpeakersEnabled, isFalse);
      expect(live(tester).isCoachEnabled, isFalse);
    });

    testWidgets('la langue source choisie est celle du direct', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      final Finder en = find.descendant(of: home, matching: find.text('EN'));
      expect(en, findsOneWidget);

      await tester.tap(en);
      await settle(tester);
      await tester.tap(find.text('ES').hitTestable().last);
      await settle(tester);

      expect(live(tester).translationFrom, 'es');
      expect(live(tester).translationTo, 'fr');
    });

    testWidgets('coach en direct indisponible : interrupteur désactivé, la '
        'raison est dite', (WidgetTester tester) async {
      await pumpApp(tester, liveCoachAvailable: false);

      expect(
        switchWidget(tester, LocaleKeys.coach_live_option, home).onChanged,
        isNull,
      );
      expect(
        option(LocaleKeys.coach_live_unavailable, home).hitTestable(),
        findsOneWidget,
      );
      // Les autres options restent utilisables.
      expect(
        switchWidget(
          tester,
          LocaleKeys.transcription_live_coach_option,
          home,
        ).onChanged,
        isNotNull,
      );
    });

    testWidgets('coach en direct disponible : interrupteur actif, pas de '
        'raison', (WidgetTester tester) async {
      await pumpApp(tester);

      expect(
        switchWidget(tester, LocaleKeys.coach_live_option, home).onChanged,
        isNotNull,
      );
      expect(option(LocaleKeys.coach_live_unavailable, home), findsNothing);
    });

    // macos/Runner ne fixe pas de largeur minimale : 800 × 600 est la taille
    // d'ouverture (MainMenu.xib), barre latérale de 220 comprise.
    testWidgets('fenêtre de 800 × 600 : rien ne déborde', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        liveCoachAvailable: false,
        size: const Size(800, 600),
      );

      expect(tester.takeException(), isNull);
      expectAllOptions(tester, home);
      for (final String key in all) {
        expect(
          tester.getRect(option(key, home)).left,
          greaterThanOrEqualTo(220),
          reason: key,
        );
        expect(
          tester.getRect(switchOf(tester, key, home)).right,
          lessThanOrEqualTo(800),
          reason: key,
        );
      }
    });
  });

  group('après une réunion', () {
    for (final bool coach in <bool>[true, false]) {
      testWidgets('Arrêter, quitter la note, revenir à l\'accueil : la barre '
          'est là (coach ${coach ? 'activé' : 'coupé'})', (
        WidgetTester tester,
      ) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final _Fakes f = await pumpApp(tester);
        f.live.show(
          LiveTranscriptionState.initial().copyWith(isCoachEnabled: coach),
        );
        await tapNewNote(tester);
        expect(liveScreen, findsOneWidget);

        await tester.tap(
          find.text(LocaleKeys.transcription_live_stop.tr()).hitTestable(),
        );
        await settle(tester);
        // La note s'ouvre ; Retour, puis Accueil dans la barre latérale.
        await tester.tap(
          find.bySemanticsLabel('common.action.back'.tr()).first,
        );
        await settle(tester);
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey<String>('oats-sidebar')),
            matching: find.text('nav.home'.tr()),
          ),
        );
        await settle(tester);

        expect(home, findsOneWidget);
        expectAllOptions(tester, home);
        // Le réglage de la réunion est gardé.
        expect(
          switchWidget(
            tester,
            LocaleKeys.transcription_live_coach_option,
            home,
          ).value,
          coach,
        );
        handle.dispose();
      });
    }
  });

  group('accueil, note en cours', () {
    final Map<String, LiveTranscriptionState> busy =
        <String, LiveTranscriptionState>{
          'enregistrement': LiveTranscriptionState.initial().copyWith(
            isRecording: true,
          ),
          'pause': LiveTranscriptionState.initial().copyWith(
            isRecording: true,
            isPaused: true,
          ),
        };

    busy.forEach((String name, LiveTranscriptionState state) {
      testWidgets('$name : les options de démarrage disparaissent, puis '
          'reviennent à l\'arrêt', (WidgetTester tester) async {
        final _Fakes f = await pumpApp(tester, liveCoachAvailable: false);
        expectAllOptions(tester, home);

        f.live.show(state);
        await settle(tester);
        expect(home, findsOneWidget);
        for (final String key in <String>[
          ...startOnly,
          LocaleKeys.coach_live_unavailable,
        ]) {
          expect(option(key, home), findsNothing, reason: key);
        }

        f.live.show(LiveTranscriptionState.initial());
        await settle(tester);
        expectAllOptions(tester, home);
      });
    });
  });

  group('l\'écran du direct garde sa barre', () {
    Future<_Fakes> pumpLive(WidgetTester tester) async {
      final _Fakes f = await pumpApp(tester);
      await tapNewNote(tester);
      expect(liveScreen, findsOneWidget);
      return f;
    }

    testWidgets('à l\'arrêt : les quatre interrupteurs', (
      WidgetTester tester,
    ) async {
      final _Fakes f = await pumpLive(tester);
      f.live.show(LiveTranscriptionState.initial());
      await settle(tester);

      expectAllOptions(tester, liveScreen);
    });

    testWidgets('pendant l\'enregistrement : la traduction seule', (
      WidgetTester tester,
    ) async {
      await pumpLive(tester);

      switchOf(
        tester,
        LocaleKeys.transcription_live_translation_option,
        liveScreen,
      );
      expect(
        find.descendant(of: liveScreen, matching: find.byType(OatsSwitch)),
        findsOneWidget,
      );
    });
  });
}
