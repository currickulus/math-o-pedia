import 'package:flutter_test/flutter_test.dart';
import 'package:math_o_pedia/utils/trig_solver.dart';

void main() {
  String solved(String input) => solveTrigProblem(input).join('\n');

  test('inverse sine of -sqrt(2)/2', () {
    final text = solved(r'sin^-1(-sqrt(2)/2)');
    expect(text, contains(r'-\frac{\pi}{4}'));
  });

  test('keyboard inverse sine', () {
    final text = solved(r'sin^(-1)*(-((sqrt(2))/(2)))');
    expect(text, contains(r'-\frac{\pi}{4}'));
  });

  test('cosine of inverse tangent of -1', () {
    final text = solved(r'cos(tan^-1(-1))');
    expect(text, contains(r'\tan^{-1}\left(-1\right) = -\frac{\pi}{4}'));
    expect(text, contains(r'\textbf{Answer: } \frac{\sqrt{2}}{2}'));
  });

  test('four sine solutions of 4sin^2 x - 3 = 0', () {
    final text = solved('4sin^2 x - 3 = 0');
    expect(
      text,
      contains(
        r'\textbf{Answer: } x = \frac{\pi}{3}, \frac{2\pi}{3}, \frac{4\pi}{3}, \frac{5\pi}{3}',
      ),
    );
    expect(text, isNot(contains(r'\frac{\pi}{6}')));
  });

  test('power reduction of sin^4 x', () {
    final text = solved('sin^4 x');
    expect(
      text,
      contains(
        r'\textbf{Answer: } \frac{3}{8} - \frac{1}{2}\cos 2x + \frac{1}{8}\cos 4x',
      ),
    );
  });

  test('cosine from tangent in quadrant III', () {
    final text = solved('tan=12/5, Q3');
    expect(text, contains(r'\textbf{Answer: } \cos\theta = -\frac{5}{13}'));
  });

  test('cosine from tangent on the given interval', () {
    final text = solved('tan=12/5, pi<x<3pi/2');
    expect(text, contains(r'-\frac{5}{13}'));
  });

  test('square and collect to sin^2', () {
    final text = solved('(1-cos x)^2+2cos x-2cos^2 x');
    expect(text, contains(r'\textbf{Answer: } \sin^{2} x'));
  });

  test('sum of those fractions is 2sec^2', () {
    final text = solved('1/(1+sin x)+1/(1-sin x)');
    expect(text, contains(r'\textbf{Answer: } 2\sec^{2} x'));
  });

  test('cosine of a difference of standard angles', () {
    final text = solved('cos(3pi/4-pi/3)');
    expect(text, contains(r'\frac{-\sqrt{2}+\sqrt{6}}{4}'));
  });

  test('dot product', () {
    final text = solved('(-7i-4j) dot (3i-5j)');
    expect(text, contains(r'\textbf{Answer: } -1'));
  });

  test('bracket dot product', () {
    final text = solved('<-7,-4> dot <3,-5>');
    expect(text, contains(r'\textbf{Answer: } -1'));
  });

  test('polar quotient in rectangular form', () {
    const answer = r'\textbf{Answer: } \frac{-3\sqrt{3}}{4}+\frac{3}{4}i';
    expect(
      solved(
        '15(cos(7pi/6)+i sin(7pi/6))/10(cos(pi/3)+i sin(pi/3))',
      ),
      contains(answer),
    );
    expect(
      solved(
        r'15(\cos(\frac{7\pi}{6})+i\sin(\frac{7\pi}{6}))/10(\cos(\frac{\pi}{3})+i\sin(\frac{\pi}{3}))',
      ),
      contains(answer),
    );
  });

  test('zeros of r = 1 + 2 cos theta', () {
    final text = solved('r=1+2cos x');
    expect(text,
        contains(r'\textbf{Answer: } \theta = \frac{2\pi}{3}, \frac{4\pi}{3}'));
    expect(text, isNot(contains(r'\frac{7\pi}{6}')));
  });

  test('r = -10 sec theta is the vertical line x = -10', () {
    final text = solved('r=-10sec x');
    expect(text, contains(r'\textbf{Answer: } x = -10'));
  });
}
