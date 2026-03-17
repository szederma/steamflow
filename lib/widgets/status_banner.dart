import 'package:flutter/material.dart';

enum NoticeType { ok, info, err }

class StatusBanner extends StatelessWidget {
  final String message;
  final NoticeType type;
  final EdgeInsetsGeometry? margin;

  const StatusBanner({
    super.key,
    required this.message,
    this.type = NoticeType.info,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    // Colors inspired by index.html
    const ok = Color(0xFF43B581);
    const info = Color(0xFF7CB7FF);
    const err = Color(0xFFE4717A);

    Color fg;
    Color bg;
    Color brd;
    switch (type) {
      case NoticeType.ok:
        fg = ok;
        bg = ok.withValues(alpha:.10);
        brd = ok.withValues(alpha:.20);
      case NoticeType.info:
        fg = info;
        bg = info.withValues(alpha:.10);
        brd = info.withValues(alpha:.20);
      case NoticeType.err:
        fg = err;
        bg = err.withValues(alpha:.10);
        brd = err.withValues(alpha:.20);
    }

    return Container(
      margin: margin ?? const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: brd, width: 1),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
