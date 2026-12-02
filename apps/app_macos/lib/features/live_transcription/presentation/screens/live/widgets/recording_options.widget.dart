import 'package:core_presentation/core_presentation.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ici_transcript/core/providers/services/live_coach.service.provider.dart';
import 'package:ici_transcript/features/live_transcription/presentation/screens/live/live_transcription.state.dart';
import 'package:ici_transcript/features/live_transcription/presentation/screens/live/live_transcription.view_model.dart';
import 'package:ici_transcript/generated/translations/locale_keys.g.dart';

/// Options d'enregistrement : coach anglais, coach en direct, interlocuteurs
/// (à l'arrêt seulement) et traduction, avec la raison du coach en direct
/// désactivé sous la barre.
///
/// Partagée par l'écran du direct et l'accueil. [embedded] : sans bordure ni
/// marge latérale, pour s'aligner dans une colonne déjà cadrée.
class RecordingOptions extends ConsumerWidget {
  /// Crée les options d'enregistrement.
  const RecordingOptions({super.key, this.embedded = false});

  /// Dans une colonne de contenu : ni filet, ni marge latérale.
  final bool embedded;

  static const Map<String, String> _langs = <String, String>{
    'en': 'EN',
    'fr': 'FR',
    'es': 'ES',
    'de': 'DE',
    'it': 'IT',
    'pt': 'PT',
    'nl': 'NL',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Oats o = context.oats;
    // Seuls les champs utilisés : pas de rebuild à chaque segment ou tick.
    final ({
      bool idle,
      bool coach,
      bool liveCoach,
      bool speakers,
      bool translation,
      String from,
      String to,
    })
    s = ref.watch(
      liveTranscriptionViewModelProvider.select(
        (LiveTranscriptionState s) => (
          idle: !s.isRecording && !s.isPaused,
          coach: s.isCoachEnabled,
          liveCoach: s.isLiveCoachEnabled,
          speakers: s.isLiveSpeakersEnabled,
          translation: s.isTranslationEnabled,
          from: s.translationFrom,
          to: s.translationTo,
        ),
      ),
    );
    final LiveTranscriptionViewModel vm = ref.read(
      liveTranscriptionViewModelProvider.notifier,
    );
    final AsyncValue<bool> availability = ref.watch(liveCoachAvailableProvider);
    final bool available = availability.value ?? false;
    final double gutter = embedded ? 0 : OatsSpace.xl;
    Widget group(List<Widget> children) =>
        Row(mainAxisSize: MainAxisSize.min, children: children);
    // Options groupées : à l'étroit, elles passent à la ligne au lieu de
    // sortir de l'écran.
    final Widget bar = Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsets.symmetric(
        horizontal: gutter,
        vertical: OatsSpace.xxs,
      ),
      decoration: embedded
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: o.line)),
            ),
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: OatsSpace.lg,
        children: <Widget>[
          if (s.idle) ...<Widget>[
            group(<Widget>[
              _optionLabel(
                o,
                Icons.school_outlined,
                LocaleKeys.transcription_live_coach_option.tr(),
              ),
              OatsSwitch(value: s.coach, onChanged: (_) => vm.toggleCoach()),
            ]),
            // « Coach en direct » : disponible seulement avec un fournisseur
            // en ligne configuré et autorisé ; sinon désactivé, et la raison
            // est dite sous les options.
            MergeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _optionLabel(
                    o,
                    Icons.bolt_outlined,
                    LocaleKeys.coach_live_option.tr(),
                  ),
                  OatsSwitch(
                    value: available && s.liveCoach,
                    onChanged: available ? (_) => vm.toggleLiveCoach() : null,
                  ),
                ],
              ),
            ),
            group(<Widget>[
              Tooltip(
                message: LocaleKeys.transcription_live_speakers_tooltip.tr(),
                child: _optionLabel(
                  o,
                  Icons.groups_outlined,
                  LocaleKeys.transcription_live_speakers_option.tr(),
                ),
              ),
              OatsSwitch(
                value: s.speakers,
                onChanged: (_) => vm.toggleLiveSpeakers(),
              ),
            ]),
          ],
          group(<Widget>[
            _optionLabel(
              o,
              Icons.translate,
              LocaleKeys.transcription_live_translation_option.tr(),
            ),
            const SizedBox(width: OatsSpace.sm),
            _langDropdown(
              o,
              s.from,
              (String v) => vm.setTranslationLangs(from: v),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: OatsSpace.xs),
              child: Icon(Icons.arrow_forward, size: 12, color: o.faint),
            ),
            _langDropdown(o, s.to, (String v) => vm.setTranslationLangs(to: v)),
            OatsSwitch(
              value: s.translation,
              onChanged: (_) => vm.toggleTranslation(),
            ),
          ]),
        ],
      ),
    );
    // Avant de démarrer : pourquoi « Coach en direct » est désactivé (une
    // ligne discrète, alignée comme les options).
    final bool showReason = s.idle && availability.value == false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        bar,
        if (showReason)
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, OatsSpace.xs + 2, gutter, 0),
            child: Text(
              LocaleKeys.coach_live_unavailable.tr(),
              textAlign: TextAlign.right,
              style: o.meta.copyWith(color: o.faint),
            ),
          ),
      ],
    );
  }

  Widget _optionLabel(Oats o, IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Icon(icon, size: OatsIconSize.sm, color: o.muted),
      const SizedBox(width: OatsSpace.xs + 2),
      Text(label, style: o.meta),
    ],
  );

  Widget _langDropdown(Oats o, String value, void Function(String) onChanged) =>
      DropdownButton<String>(
        value: value,
        isDense: true,
        underline: const SizedBox.shrink(),
        icon: Icon(Icons.expand_more, size: OatsIconSize.sm, color: o.muted),
        style: o.meta.copyWith(color: o.ink, fontWeight: FontWeight.w500),
        dropdownColor: o.background,
        items: _langs.entries
            .map(
              (MapEntry<String, String> e) =>
                  DropdownMenuItem<String>(value: e.key, child: Text(e.value)),
            )
            .toList(),
        onChanged: (String? v) {
          if (v != null) onChanged(v);
        },
      );
}
