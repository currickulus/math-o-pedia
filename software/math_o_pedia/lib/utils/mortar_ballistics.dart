import 'dart:math' as math;

import 'rational.dart';

/// Computed firing table for a representative 80 mm fin-stabilized bomb.
///
/// Drag is a quadratic point-mass force. Drift is a small force to the right
/// of the flight path. Meteorological columns are unit corrections, applied
/// the way a firing table is used: change the range you enter in the table,
/// then read elevation, and correct azimuth for drift, crosswind, and Coriolis.
class MortarCharge {
  const MortarCharge(this.charge, this.muzzleVelocity, this.publishedMaxRange);

  final int charge;
  final double muzzleVelocity;

  /// Representative published-style maximum, in meters. The drag model has
  /// its own maximum, which depends on altitude.
  final double publishedMaxRange;
}

const Map<int, MortarCharge> mortarCharges = {
  1: MortarCharge(1, 150, 2000),
  2: MortarCharge(2, 210, 3400),
  3: MortarCharge(3, 260, 4700),
};

class StandardAir {
  const StandardAir({
    required this.temperatureK,
    required this.pressurePa,
    required this.density,
    required this.speedOfSound,
  });

  final double temperatureK;
  final double pressurePa;
  final double density;
  final double speedOfSound;

  double get temperatureC => temperatureK - 273.15;
  double get pressureHpa => pressurePa / 100;
}

class FiringTableRow {
  const FiringTableRow({
    required this.range,
    required this.elevationDeg,
    required this.elevationMils,
    required this.timeOfFlight,
    required this.driftMils,
    required this.rangePerMps,
    required this.rangePerKnotTail,
    required this.rangePerKnotHead,
    required this.milsPerKnotCross,
    required this.rangePerPercentTemp,
    required this.rangePerPercentDensity,
  });

  final double range;
  final double elevationDeg;
  final double elevationMils;
  final double timeOfFlight;

  /// Rightward drift under standard air and no wind.
  final double driftMils;

  /// Range change, in meters, for a 1 m/s faster muzzle velocity.
  final double rangePerMps;

  /// Range change for a 1-knot tail wind, and for a 1-knot head wind.
  final double rangePerKnotTail;
  final double rangePerKnotHead;

  /// Rightward deflection, in mils, for a 1-knot wind blowing to the right.
  final double milsPerKnotCross;

  /// Range change for a 1% warmer atmosphere at the same density.
  final double rangePerPercentTemp;

  /// Range change for air that is 1% denser.
  final double rangePerPercentDensity;
}

class MortarSolution {
  const MortarSolution({
    required this.charge,
    required this.muzzleVelocity,
    required this.publishedMaxRange,
    required this.modelMaxRange,
    required this.modelMinRange,
    required this.altitudeM,
    required this.verticalIntervalM,
    required this.standardAir,
    required this.rows,
    required this.chart,
    required this.chartRange,
    required this.temperaturePercent,
    required this.densityPercent,
    required this.rangeWindMps,
    required this.crosswindMps,
    required this.rangeIncreaseM,
    required this.commandRange,
    required this.commandElevationMils,
    required this.siteMils,
    required this.quadrantElevationMils,
    required this.driftMils,
    required this.crosswindMils,
    required this.coriolisMils,
    required this.deflectionLeftMils,
    required this.commandAzimuthMils,
  });

  final int charge;
  final double muzzleVelocity;
  final double publishedMaxRange;
  final double modelMaxRange;
  final double modelMinRange;
  final double altitudeM;
  final double verticalIntervalM;
  final StandardAir standardAir;
  final List<FiringTableRow> rows;
  final FiringTableRow chart;
  final double chartRange;
  final double temperaturePercent;
  final double densityPercent;
  final double rangeWindMps;
  final double crosswindMps;

  /// How much farther than the chart range the chart elevation would reach
  /// in the entered atmosphere. A tail wind makes this positive.
  final double rangeIncreaseM;
  final double commandRange;
  final double commandElevationMils;
  final double siteMils;
  final double quadrantElevationMils;
  final double driftMils;
  final double crosswindMils;
  final double coriolisMils;
  final double deflectionLeftMils;
  final double commandAzimuthMils;
}

sealed class MortarResult {}

class MortarFailure extends MortarResult {
  MortarFailure(this.message);
  final String message;
}

class MortarSuccess extends MortarResult {
  MortarSuccess(this.solution);
  final MortarSolution solution;
}

const double _g = 9.80665;
const double _omega = 7.2921159e-5;
const double _rspec = 287.058;
const double _knot = 0.514444;
const double _diameter = 0.081;
const double _mass = 4.2;
const double _cd0 = 0.12;

/// Fraction of dynamic pressure applied sideways, to the right.
const double _driftFactor = 0.004;

final double _area = math.pi * _diameter * _diameter / 4;

StandardAir standardAtmosphere(double altitudeM) {
  final h = altitudeM.clamp(0.0, 10000.0);
  final temperatureK = 288.15 - 0.0065 * h;
  final pressurePa = 101325.0 * math.pow(temperatureK / 288.15, 5.25588);
  final density = pressurePa / (_rspec * temperatureK);
  final speed = math.sqrt(1.4 * _rspec * temperatureK);
  return StandardAir(
    temperatureK: temperatureK,
    pressurePa: pressurePa,
    density: density,
    speedOfSound: speed,
  );
}

MortarResult solveMortar({
  required int charge,
  required double rangeM,
  required double altitudeM,
  required double verticalIntervalM,
  required double azimuthMils,
  required double latitudeDeg,
  required double temperatureC,
  required double pressureHpa,
  required double rangeWindMps,
  required double crosswindMps,
}) {
  final data = mortarCharges[charge];
  if (data == null) return MortarFailure('Charge $charge is not in the table.');
  if (temperatureC < -80 || temperatureC > 50) {
    return MortarFailure('Air temperature must be between -80 °C and 50 °C.');
  }
  if (pressureHpa < 400 || pressureHpa > 1100) {
    return MortarFailure('Pressure must be between 400 hPa and 1100 hPa.');
  }

  final air = standardAtmosphere(altitudeM);
  final samples = _scan(data.muzzleVelocity, air);
  if (samples.isEmpty) {
    return MortarFailure('The trajectory did not return to the ground.');
  }
  final peak = samples.reduce((a, b) => a.range >= b.range ? a : b);
  final high = <_Shot>[];
  for (final shot in samples) {
    if (shot.elevationDeg + 1e-9 < peak.elevationDeg) continue;
    if (high.isEmpty || shot.range < high.last.range - 0.5) high.add(shot);
  }
  if (high.length < 2) {
    return MortarFailure('The high-angle branch could not be built.');
  }

  final maxRange = high.first.range;
  final minRange = high.last.range;
  if (rangeM < minRange || rangeM > maxRange) {
    return MortarFailure(
      'Range must be between ${_fmt(minRange, 0)} m and ${_fmt(maxRange, 0)} m '
      'for charge $charge at this altitude.',
    );
  }

  final ranges = <double>[];
  for (var range = 800.0; range < maxRange - 80; range += 400) {
    if (range > minRange) ranges.add(range);
  }
  if (!ranges.any((range) => (range - rangeM).abs() < 1)) ranges.add(rangeM);
  ranges.sort();

  final rows = <FiringTableRow>[];
  FiringTableRow? chart;
  for (final range in ranges) {
    final row = _rowForRange(range, data.muzzleVelocity, air, high);
    if (row == null) continue;
    rows.add(row);
    if ((range - rangeM).abs() < 1) chart = row;
  }
  if (chart == null) {
    return MortarFailure('That range is not on the high-angle branch.');
  }

  final enteredT = temperatureC + 273.15;
  final enteredP = pressureHpa * 100;
  final enteredDensity = enteredP / (_rspec * enteredT);
  final temperaturePercent =
      (enteredT - air.temperatureK) / air.temperatureK * 100;
  final densityPercent = (enteredDensity - air.density) / air.density * 100;
  final tailKnots = math.max(0.0, rangeWindMps) / _knot;
  final headKnots = math.max(0.0, -rangeWindMps) / _knot;
  final crossKnots = crosswindMps / _knot;
  final rangeIncrease = tailKnots * chart.rangePerKnotTail +
      headKnots * chart.rangePerKnotHead +
      temperaturePercent * chart.rangePerPercentTemp +
      densityPercent * chart.rangePerPercentDensity;
  final commandRange = rangeM - rangeIncrease;
  if (commandRange < minRange || commandRange > maxRange) {
    return MortarFailure(
      'Corrected command range ${_fmt(commandRange, 0)} m is outside this '
      'charge (${_fmt(minRange, 0)} m to ${_fmt(maxRange, 0)} m).',
    );
  }
  final command = _shotForRange(commandRange, data.muzzleVelocity, air, high);
  if (command == null) {
    return MortarFailure(
        'The corrected range is not on the high-angle branch.');
  }

  final siteMils = math.atan2(verticalIntervalM, rangeM) * _milsPerRadian;
  final crosswindMils = crossKnots * chart.milsPerKnotCross;
  final vHoriz = data.muzzleVelocity * math.cos(_rad(chart.elevationDeg));
  final coriolisAccel =
      2 * _omega * vHoriz * math.sin(latitudeDeg * math.pi / 180);
  final coriolisMeters =
      0.5 * coriolisAccel * chart.timeOfFlight * chart.timeOfFlight;
  final coriolisMils = coriolisMeters / rangeM * _milsPerRadian;
  final deflectionLeft = chart.driftMils + crosswindMils + coriolisMils;
  var commandAzimuth = azimuthMils - deflectionLeft;
  commandAzimuth %= 6400;
  if (commandAzimuth < 0) commandAzimuth += 6400;

  return MortarSuccess(MortarSolution(
    charge: charge,
    muzzleVelocity: data.muzzleVelocity,
    publishedMaxRange: data.publishedMaxRange,
    modelMaxRange: maxRange,
    modelMinRange: minRange,
    altitudeM: altitudeM,
    verticalIntervalM: verticalIntervalM,
    standardAir: air,
    rows: rows,
    chart: chart,
    chartRange: rangeM,
    temperaturePercent: temperaturePercent,
    densityPercent: densityPercent,
    rangeWindMps: rangeWindMps,
    crosswindMps: crosswindMps,
    rangeIncreaseM: rangeIncrease,
    commandRange: commandRange,
    commandElevationMils: command.elevationDeg * 6400 / 360,
    siteMils: siteMils,
    quadrantElevationMils: command.elevationDeg * 6400 / 360 + siteMils,
    driftMils: chart.driftMils,
    crosswindMils: crosswindMils,
    coriolisMils: coriolisMils,
    deflectionLeftMils: deflectionLeft,
    commandAzimuthMils: commandAzimuth,
  ));
}

class _Shot {
  const _Shot(this.elevationDeg, this.range, this.lateral, this.time);
  final double elevationDeg;
  final double range;
  final double lateral;
  final double time;
}

List<_Shot> _scan(double muzzle, StandardAir air) {
  final shots = <_Shot>[];
  for (var elevation = 40.0; elevation <= 87.01; elevation += 0.5) {
    final hit = _fly(muzzle: muzzle, elevationDeg: elevation, air: air);
    if (hit != null) shots.add(hit);
  }
  return shots;
}

FiringTableRow? _rowForRange(
  double range,
  double muzzle,
  StandardAir air,
  List<_Shot> high,
) {
  final shot = _shotForRange(range, muzzle, air, high);
  if (shot == null) return null;
  final factors = _factors(muzzle, shot.elevationDeg, air);
  return FiringTableRow(
    range: shot.range,
    elevationDeg: shot.elevationDeg,
    elevationMils: shot.elevationDeg * 6400 / 360,
    timeOfFlight: shot.time,
    driftMils: _lateralMils(shot.lateral, shot.range),
    rangePerMps: factors.rangePerMps,
    rangePerKnotTail: factors.rangePerKnotTail,
    rangePerKnotHead: factors.rangePerKnotHead,
    milsPerKnotCross: factors.milsPerKnotCross,
    rangePerPercentTemp: factors.rangePerPercentTemp,
    rangePerPercentDensity: factors.rangePerPercentDensity,
  );
}

_Shot? _shotForRange(
  double range,
  double muzzle,
  StandardAir air,
  List<_Shot> high,
) {
  for (var i = 0; i < high.length - 1; i++) {
    final lowElev = high[i];
    final highElev = high[i + 1];
    if (range > lowElev.range + 0.5 || range < highElev.range - 0.5) continue;
    var lo = lowElev.elevationDeg;
    var hi = highElev.elevationDeg;
    _Shot? hit;
    for (var step = 0; step < 12; step++) {
      final mid = (lo + hi) / 2;
      hit = _fly(muzzle: muzzle, elevationDeg: mid, air: air);
      if (hit == null) return null;
      if (hit.range > range) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return _fly(muzzle: muzzle, elevationDeg: (lo + hi) / 2, air: air);
  }
  return null;
}

class _Factors {
  const _Factors({
    required this.rangePerMps,
    required this.rangePerKnotTail,
    required this.rangePerKnotHead,
    required this.milsPerKnotCross,
    required this.rangePerPercentTemp,
    required this.rangePerPercentDensity,
  });

  final double rangePerMps;
  final double rangePerKnotTail;
  final double rangePerKnotHead;
  final double milsPerKnotCross;
  final double rangePerPercentTemp;
  final double rangePerPercentDensity;
}

_Factors _factors(double muzzle, double elevationDeg, StandardAir air) {
  final base = _fly(muzzle: muzzle, elevationDeg: elevationDeg, air: air)!;
  final faster = _fly(
    muzzle: muzzle + 1,
    elevationDeg: elevationDeg,
    air: air,
  )!;
  final tail = _fly(
    muzzle: muzzle,
    elevationDeg: elevationDeg,
    air: air,
    windX: _knot,
  )!;
  final head = _fly(
    muzzle: muzzle,
    elevationDeg: elevationDeg,
    air: air,
    windX: -_knot,
  )!;
  final cross = _fly(
    muzzle: muzzle,
    elevationDeg: elevationDeg,
    air: air,
    windZ: _knot,
  )!;
  final dense = _fly(
    muzzle: muzzle,
    elevationDeg: elevationDeg,
    air: air,
    densityScale: 1.01,
  )!;
  final warm = _fly(
    muzzle: muzzle,
    elevationDeg: elevationDeg,
    air: air,
    temperatureK: air.temperatureK * 1.01,
    pressurePa: air.pressurePa * 1.01,
  )!;
  return _Factors(
    rangePerMps: faster.range - base.range,
    rangePerKnotTail: tail.range - base.range,
    rangePerKnotHead: head.range - base.range,
    milsPerKnotCross: _lateralMils(cross.lateral, cross.range) -
        _lateralMils(base.lateral, base.range),
    rangePerPercentTemp: warm.range - base.range,
    rangePerPercentDensity: dense.range - base.range,
  );
}

_Shot? _fly({
  required double muzzle,
  required double elevationDeg,
  required StandardAir air,
  double windX = 0,
  double windZ = 0,
  double densityScale = 1,
  double? temperatureK,
  double? pressurePa,
}) {
  final temperature = temperatureK ?? air.temperatureK;
  final pressure = pressurePa ?? air.pressurePa;
  final density = pressure / (_rspec * temperature) * densityScale;
  final sound = math.sqrt(1.4 * _rspec * temperature);
  final theta = _rad(elevationDeg);
  var vx = muzzle * math.cos(theta);
  var vy = muzzle * math.sin(theta);
  var vz = 0.0;
  var x = 0.0;
  var y = 0.01;
  var z = 0.0;
  var t = 0.0;
  const dt = 0.05;
  while (t < 220) {
    final vrx = vx - windX;
    final vry = vy;
    final vrz = vz - windZ;
    final speed = math.sqrt(vrx * vrx + vry * vry + vrz * vrz);
    final mach = speed / sound;
    final over = math.max(0.0, mach - 0.6);
    final cd = _cd0 * (1 + 0.25 * over * over);
    final q = 0.5 * density * cd * _area / _mass;
    var ax = -q * speed * vrx;
    final ay = -_g - q * speed * vry;
    var az = -q * speed * vrz;
    final horizontal = math.sqrt(vx * vx + vz * vz);
    if (horizontal > 1e-6) {
      final drift =
          _driftFactor * (0.5 * density * _area / _mass) * speed * speed;
      ax += drift * (-vz / horizontal);
      az += drift * (vx / horizontal);
    }
    final vx2 = vx + ax * dt;
    final vy2 = vy + ay * dt;
    final vz2 = vz + az * dt;
    x += 0.5 * (vx + vx2) * dt;
    y += 0.5 * (vy + vy2) * dt;
    z += 0.5 * (vz + vz2) * dt;
    vx = vx2;
    vy = vy2;
    vz = vz2;
    t += dt;
    if (y <= 0 && vy < 0) return _Shot(elevationDeg, x, z, t);
  }
  return null;
}

const double _milsPerRadian = 6400 / (2 * math.pi);

double _lateralMils(double lateral, double range) {
  if (range.abs() < 1e-6) return 0;
  return math.atan2(lateral, range) * _milsPerRadian;
}

double _rad(double degrees) => degrees * math.pi / 180;

String _fmt(double value, int decimals) => rationalPlain(value);
