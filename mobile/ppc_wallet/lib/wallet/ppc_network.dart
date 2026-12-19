import 'package:coinlib/coinlib.dart';

/// PoolPayCoin (PPC) mainnet parameters, taken directly from
/// poolpaycoin/src/src/kernel/chainparams.cpp (CPoolPayMainParams), not assumed.
final ppcMainnet = Network(
  wifPrefix: 183,
  p2pkhPrefix: 55,
  p2shPrefix: 20,
  privHDPrefix: 0x0488ADE4,
  pubHDPrefix: 0x0488B21E,
  bech32Hrp: "ppc",
  messagePrefix: "PoolPayCoin Signed Message:\n",
  minFee: BigInt.from(1000),
  minOutput: BigInt.from(1000),
  feePerKb: BigInt.from(1000),
);
