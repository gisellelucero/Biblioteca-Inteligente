import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

class NfcService {
  static bool _leyendo = false;

  // ====================================================
  // COMPROBAR COMPATIBILIDAD NFC
  // ====================================================

  static Future<bool> disponible() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }

    final estado = await NfcManager.instance.checkAvailability();

    return estado == NfcAvailability.enabled;
  }

  // ====================================================
  // LEER ETIQUETA O TARJETA NFC
  // ====================================================

  static Future<String> leerEtiqueta() async {
    if (_leyendo) {
      throw Exception('Ya existe una lectura NFC en proceso.');
    }

    if (!await disponible()) {
      throw Exception('El NFC no está disponible o está desactivado.');
    }

    if (_leyendo) {
      throw Exception('Ya existe una lectura NFC en proceso.');
    }

    _leyendo = true;

    final resultado = Completer<String>();
    bool sesionIniciada = false;

    try {
      await NfcManager.instance.startSession(
        pollingOptions: {NfcPollingOption.iso14443},

        onDiscovered: (tag) async {
          if (resultado.isCompleted) return;

          try {
            // Obtener etiqueta Android.
            final etiqueta = NfcTagAndroid.from(tag);

            if (etiqueta == null) {
              resultado.completeError(Exception('Etiqueta NFC no compatible.'));

              return;
            }

            // Obtener UID correctamente.
            final uid = etiqueta.id
                .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
                .join()
                .toUpperCase();

            if (uid.isEmpty) {
              resultado.completeError(Exception('No se pudo obtener el UID.'));

              return;
            }

            resultado.complete(uid);
          } catch (e) {
            if (!resultado.isCompleted) {
              resultado.completeError(e);
            }
          }
        },
      );

      sesionIniciada = true;

      return await resultado.future.timeout(
        const Duration(seconds: 30),

        onTimeout: () {
          throw TimeoutException('No se detectó ninguna etiqueta NFC.');
        },
      );
    } finally {
      try {
        if (sesionIniciada) {
          await NfcManager.instance.stopSession();
        }
      } finally {
        _leyendo = false;
      }
    }
  }

  // ====================================================
  // NORMALIZAR UID
  // ====================================================

  static String normalizarUid(String uid) {
    return uid.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  }
}
