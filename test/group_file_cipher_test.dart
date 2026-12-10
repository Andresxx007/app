import 'dart:convert';

import 'package:bitacora/core/share/group_events.dart';
import 'package:bitacora/core/share/group_file_cipher.dart';
import 'package:bitacora/core/share/group_package.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const invite = 'ABCD1234EFGH5678';
  const cipher = FakeGroupFileCipher();

  GroupPackage sample() => GroupPackage(
        groupUuid: 'g-1',
        fromMemberUuid: 'm-1',
        exportedAt: DateTime.utc(2026, 12, 3, 15),
        events: [
          GroupEvent(
            eventUuid: 'e-1',
            authorUuid: 'm-1',
            kind: GroupEventKind.addExpense,
            payload: const {
              'amountCents': 2500,
              'note': 'Pan',
              'payerUuid': 'm-1',
              'parts': ['m-1'],
            },
            occurredAt: DateTime.utc(2026, 12, 1),
          ),
        ],
      );

  test('encodeFile + decodeFile redondo con FakeCipher', () async {
    final pkg = sample();
    final file = await pkg.encodeFile(invite, cipher: cipher);
    final head = utf8.decode(file.take(GroupPackage.aesMagic.length).toList());
    expect(head, GroupPackage.aesMagic);
    // El envoltorio AES está delante; el claro solo no es el archivo completo.
    expect(file, isNot(equals(pkg.encodePlain(invite))));

    final back = await GroupPackage.decodeFile(file, invite, cipher: cipher);
    expect(back.groupUuid, pkg.groupUuid);
    expect(back.events, hasLength(1));
    expect(back.events.single.payload['note'], 'Pan');
  });

  test('código incorrecto no abre el archivo cifrado', () async {
    final file = await sample().encodeFile(invite, cipher: cipher);
    expect(
      () => GroupPackage.decodeFile(file, 'XXXX9999YYYY0000', cipher: cipher),
      throwsA(isA<FormatException>()),
    );
  });

  test('paquete viejo en claro sigue abriendo', () async {
    final plain = sample().encodePlain(invite);
    expect(utf8.decode(plain).startsWith(GroupPackage.magic), isTrue);
    final back = await GroupPackage.decodeFile(plain, invite, cipher: cipher);
    expect(back.groupUuid, 'g-1');
  });
}
