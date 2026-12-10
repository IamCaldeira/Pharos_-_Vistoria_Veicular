import 'package:app/ui/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tema usa as cores e a fonte do app', () {
    final tema = temaPharos();
    expect(tema.colorScheme.primary, const Color(0xFF0F3D7A));
    expect(tema.colorScheme.secondary, const Color(0xFFF97316));
    expect(tema.textTheme.bodyMedium!.fontFamily, 'Inter');
  });
}
