import 'package:coinlib/coinlib.dart';
import 'key_manager.dart';
import 'wallet_api.dart';

class InsufficientFunds implements Exception {
  final BigInt available;
  final BigInt needed;
  InsufficientFunds(this.available, this.needed);
}

/// Builds, signs and serialises a single-recipient P2WPKH transaction,
/// selecting UTXOs oldest/largest-first until the amount + fee is covered,
/// sending any change back to the wallet's own address. Does NOT broadcast --
/// call WalletApi.broadcast separately so the caller can show a confirmation
/// first.
class SendTxBuilder {
  static const dustLimit = 1000; // atomic units, matches ppcMainnet.minOutput

  static Future<({String rawHex, BigInt fee, BigInt totalSpent})> build({
    required PpcWallet wallet,
    required List<Utxo> utxos,
    required P2WPKHAddress toAddress,
    required BigInt amountAtomic,
    required BigInt feeRatePerKb,
  }) {
    // Largest-first selection keeps the input count (and so the tx size/fee)
    // as small as possible for a typical send.
    final sorted = [...utxos]..sort((a, b) => b.amountAtomic.compareTo(a.amountAtomic));

    final selected = <Utxo>[];
    BigInt selectedTotal = BigInt.zero;
    // 10 (version+locktime+marker/flag) + ~68/input + ~31/output, refined below once inputs are known.
    BigInt estimateFee(int inputCount, int outputCount) {
      final vbytes = 11 + inputCount * 68 + outputCount * 31;
      return (feeRatePerKb * BigInt.from(vbytes)) ~/ BigInt.from(1000) + BigInt.one;
    }

    for (final u in sorted) {
      selected.add(u);
      selectedTotal += u.amountAtomic;
      final feeWithChange = estimateFee(selected.length, 2);
      if (selectedTotal >= amountAtomic + feeWithChange) break;
    }

    final feeNoChange = estimateFee(selected.length, 1);
    final feeWithChange = estimateFee(selected.length, 2);
    if (selectedTotal < amountAtomic + feeNoChange) {
      throw InsufficientFunds(selectedTotal, amountAtomic + feeNoChange);
    }

    final changeAtomic = selectedTotal - amountAtomic - feeWithChange;
    final useChange = changeAtomic >= BigInt.from(dustLimit);
    final fee = useChange ? feeWithChange : (selectedTotal - amountAtomic);

    // Explicit version 2 (standard Bitcoin-Core-style, not coinlib's Peercoin-
    // oriented default of 3) -- matches poolpaycoind's own consensus (CSV
    // active from genesis, which is Bitcoin Core semantics, not Peercoin's).
    var tx = Transaction(version: 2, inputs: [], outputs: []);
    for (final u in selected) {
      tx = tx.addInput(P2WPKHInput(
        prevOut: OutPoint.fromHex(u.txid, u.vout),
        publicKey: wallet.privateKey.pubkey,
      ));
    }
    tx = tx.addOutput(Output.fromProgram(amountAtomic, toAddress.program));
    if (useChange) {
      tx = tx.addOutput(Output.fromProgram(changeAtomic, wallet.address.program));
    }

    for (var i = 0; i < selected.length; i++) {
      tx = tx.signLegacyWitness(
        inputN: i,
        key: wallet.privateKey,
        value: selected[i].amountAtomic,
      );
    }

    return Future.value((rawHex: tx.toHex(), fee: fee, totalSpent: amountAtomic + fee));
  }
}
