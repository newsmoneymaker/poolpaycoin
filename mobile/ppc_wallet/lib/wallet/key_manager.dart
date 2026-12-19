import 'package:bip39/bip39.dart' as bip39;
import 'package:coinlib/coinlib.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'ppc_network.dart';

const _mnemonicKey = 'ppc_mnemonic_v1';
// Fixed single-address derivation path for v1 (not a standard registered
// coin_type -- this wallet is self-contained, nothing else needs to derive
// the same path).
const _derivationPath = "m/84'/9999'/0'/0/0";

class PpcWallet {
  final String mnemonic;
  final ECPrivateKey privateKey;
  final P2WPKHAddress address;

  PpcWallet._(this.mnemonic, this.privateKey, this.address);

  static PpcWallet _fromMnemonic(String mnemonic) {
    final seed = bip39.mnemonicToSeed(mnemonic);
    final root = HDPrivateKey.fromSeed(seed);
    final child = root.derivePath(_derivationPath);
    final addr = P2WPKHAddress.fromPublicKey(
      child.privateKey.pubkey,
      hrp: ppcMainnet.bech32Hrp,
    );
    return PpcWallet._(mnemonic, child.privateKey, addr);
  }

  String get addressString => address.toString();
}

class KeyManager {
  static const _storage = FlutterSecureStorage();

  /// Returns the existing wallet, or null if none has been created yet.
  static Future<PpcWallet?> loadExisting() async {
    final saved = await _storage.read(key: _mnemonicKey);
    if (saved == null) return null;
    return PpcWallet._fromMnemonic(saved);
  }

  /// Generates a brand new 12-word mnemonic, stores it, and returns the wallet.
  /// Caller is responsible for showing the mnemonic to the user ONCE for backup
  /// before this is called -- there is no server-side copy, ever.
  static Future<PpcWallet> createNew() async {
    final mnemonic = bip39.generateMnemonic();
    await _storage.write(key: _mnemonicKey, value: mnemonic);
    return PpcWallet._fromMnemonic(mnemonic);
  }

  /// Restores a wallet from a user-supplied mnemonic (import flow).
  static Future<PpcWallet> importMnemonic(String mnemonic) async {
    final trimmed = mnemonic.trim();
    if (!bip39.validateMnemonic(trimmed)) {
      throw ArgumentError('Invalid recovery phrase');
    }
    await _storage.write(key: _mnemonicKey, value: trimmed);
    return PpcWallet._fromMnemonic(trimmed);
  }

  static Future<void> wipe() async {
    await _storage.delete(key: _mnemonicKey);
  }
}
