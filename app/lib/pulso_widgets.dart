import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'identity.dart';

class Primary extends StatelessWidget {
  const Primary(
    this.label, {
    super.key,
    required this.action,
    this.icon = Icons.arrow_forward_rounded,
    this.working = false,
  });
  final String label;
  final VoidCallback? action;
  final IconData icon;
  final bool working;
  @override
  Widget build(BuildContext context) {
    final available = action != null;
    return Semantics(
      button: true,
      enabled: available,
      child: Material(
        borderRadius: BorderRadius.circular(15),
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: working
                  ? const [Color(0xff1a1830), Color(0xff201c39)]
                  : available
                  ? const [
                      Color(0xffae9bff),
                      Color(0xffc7b9ff),
                      Color(0xffb5a3ff),
                    ]
                  : const [Color(0xff665f8a), Color(0xff736b96)],
            ),
          ),
          child: InkWell(
            onTap: action,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 25),
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: headline(
                          17.5,
                          weight: 660,
                          color: available ? ink : const Color(0xfff0ecff),
                        ),
                      ),
                    ),
                    if (!working)
                      Icon(
                        icon,
                        size: 25,
                        color: available ? ink : const Color(0xffebe6ff),
                      )
                    else
                      const SizedBox(width: 25),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ModeTabs extends StatelessWidget {
  const ModeTabs({super.key, required this.encoding, required this.switchTo});
  final bool encoding;
  final ValueChanged<bool>? switchTo;
  @override
  Widget build(BuildContext context) {
    final small =
        MediaQuery.textScalerOf(context).scale(27) > 32 ||
        MediaQuery.sizeOf(context).width < 355;
    return Wrap(
      spacing: small ? 18 : 24,
      runSpacing: 4,
      children: [
        for (final encode in [true, false])
          Semantics(
            selected: encoding == encode,
            button: true,
            child: InkWell(
              onTap: switchTo == null ? null : () => switchTo!(encode),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      encode ? 'Encode' : 'Decode',
                      style: headline(
                        small ? 23 : 27,
                        weight: encoding == encode ? 680 : 500,
                        color: encoding == encode
                            ? light
                            : const Color(0xffaaa8c6),
                      ),
                    ),
                    const SizedBox(height: 7),
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 210),
                      height: 4,
                      width: encoding == encode ? 24 : 0,
                      decoration: BoxDecoration(
                        color: violet,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class FramePhoto extends StatelessWidget {
  const FramePhoto({
    super.key,
    required this.png,
    required this.height,
    required this.onOpen,
    this.change,
    this.remove,
  });
  final Uint8List png;
  final VoidCallback? change, remove, onOpen;
  final double height;

  Widget frosted(Widget child) => Material(
    color: const Color(0xc2090919),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: .21)),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(19),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            button: true,
            label: 'View full image',
            child: GestureDetector(
              onTap: onOpen,
              child: Image.memory(
                png,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
            ),
          ),
          if (change != null)
            Positioned(
              right: 11,
              bottom: 10,
              child: frosted(
                InkWell(
                  onTap: change,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.swap_horiz, size: 18, color: light),
                        SizedBox(width: 6),
                        Text(
                          'Change',
                          style: TextStyle(
                            color: light,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (remove != null || change == null && onOpen != null)
            Positioned(
              top: remove != null ? 6 : null,
              bottom: remove == null ? 6 : null,
              right: 6,
              child: Semantics(
                button: true,
                label: remove != null ? 'Remove image' : 'Enlarge photo',
                child: InkWell(
                  onTap: remove ?? onOpen,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: frosted(
                      Padding(
                        padding: const EdgeInsets.all(7),
                        child: Icon(
                          remove != null
                              ? Icons.close_rounded
                              : Icons.fullscreen_rounded,
                          size: 19,
                          color: light,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline_rounded, color: alert, size: 20),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: alert, fontSize: 14.5, height: 1.45),
          ),
        ),
      ],
    ),
  );
}

class StatusLine extends StatelessWidget {
  const StatusLine(this.protected, {super.key, this.reading = false});
  final bool protected, reading;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        protected ? Icons.lock_outline : Icons.lock_open_outlined,
        size: 17,
        color: protected ? violet : dim,
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(
          protected
              ? (reading ? 'Password verified' : 'Password protected')
              : (reading ? 'Unencrypted · Checksum passed' : 'Unencrypted'),
          style: TextStyle(
            color: protected ? violet : dim,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
    ],
  );
}

String sentence(String text) {
  final s = text.replaceAllMapped(RegExp(r"\bi\b"), (_) => 'I');
  return s.isEmpty ? s : s.substring(0, 1).toUpperCase() + s.substring(1);
}

Future<void> copyReading(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Copied'),
        duration: Duration(milliseconds: 1300),
      ),
    );
}

class Reading extends StatefulWidget {
  const Reading(this.value, {super.key});
  final Map<String, dynamic> value;
  @override
  State<Reading> createState() => _ReadingState();
}

class _ReadingState extends State<Reading> {
  bool? expanded;
  @override
  Widget build(BuildContext context) {
    final data = widget.value;
    final literal = data['literal'] as String;
    final display = data['reading'] as String;
    final exact = data['exact'] == true;
    final uncertain =
        !exact && (display != literal || data['uncertain'] == true);
    final show = expanded ?? uncertain;
    final alternative = data['alternative'] as String;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: StatusLine(data['protected'] == true, reading: true),
        ),
        const SizedBox(height: 13),
        SelectableText(sentence(display), style: headline(22, weight: 560)),
        const SizedBox(height: 10),
        if (uncertain) ...[
          const Notice('Suggested spacing. Check the literal text.'),
          if (alternative.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SelectableText(
                'Another reading · ${sentence(alternative)}',
                style: caption,
              ),
            ),
        ] else if (exact)
          const Text('Word breaks preserved.', style: caption),
        const SizedBox(height: 20),
        const Divider(height: 1, color: Color(0xff39384b)),
        Semantics(
          button: true,
          expanded: show,
          child: InkWell(
            onTap: () => setState(() => expanded = !show),
            child: SizedBox(
              height: 50,
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Literal text',
                      style: TextStyle(color: Color(0xffddd6ff), fontSize: 15),
                    ),
                  ),
                  Icon(
                    show ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: violet,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (show)
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  literal,
                  style: const TextStyle(fontSize: 15, color: dim),
                ),
              ),
              IconButton(
                tooltip: 'Copy literal text',
                icon: const Icon(Icons.copy_outlined, color: violet, size: 18),
                onPressed: () => copyReading(context, literal),
              ),
            ],
          ),
      ],
    );
  }
}
