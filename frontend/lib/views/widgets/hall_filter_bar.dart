import 'package:flutter/material.dart';
import '../../models/hall_model.dart';

/// "Hall: All halls / Hall A / ..." dropdown. [selectedHallId] == null means all halls.
class HallFilterBar extends StatelessWidget {
  static const String _all = '__all__';

  final List<HallModel> halls;
  final String? selectedHallId;
  final ValueChanged<String?> onChanged;

  const HallFilterBar({
    super.key,
    required this.halls,
    required this.selectedHallId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final valid = selectedHallId != null && halls.any((h) => h.id == selectedHallId);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.meeting_room_outlined, color: Color(0xFF0F172A), size: 20),
          const SizedBox(width: 10),
          const Text('Hall:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: valid ? selectedHallId : _all,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: _all,
                    child: Text('All halls',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  for (final h in halls)
                    DropdownMenuItem(
                      value: h.id,
                      child: Text(h.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                ],
                onChanged: (v) => onChanged(v == _all ? null : v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
