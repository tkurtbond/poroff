MODULE TroffEnvTest;
(* Tests of TroffEnv: .ev with numbers and names, the push-down list,
   .evc and \n[.ev]. It does what troff does for the document ev.tr,
   below, and then for ev.tr followed by each of four endings that
   stop troff with "cannot do ev." (or did, in the reference), each run
   on its own; the .tm lines
   (in TroffEnvTest.expected) and messages (in .errors) are the
   reference troff's (191015-2e9b0c6, on Fedora, 2026-12-07), run as
   troff -z ev.tr. The .ll lines set env.ll, and \n(.l reads it, as
   troff's do, from 6.5i, 468000 units, as troff's start sets it. Then
   what the document can't show is checked by hand: .evc's own .hcode,
   lines kept apart, and no \@{ open after .evc.

     .do xflag 3
     .tm 1 ev=\n[.ev] l=\n(.l
     .ll 5i
     .ev 1
     .tm 2 ev=\n[.ev] l=\n(.l
     .ll 3i
     .ev 2
     .tm 3 ev=\n[.ev] l=\n(.l
     .ev
     .tm 4 ev=\n[.ev] l=\n(.l
     .ev
     .tm 5 ev=\n[.ev] l=\n(.l
     .ev
     .tm 6 ev=\n[.ev] l=\n(.l
     .ev 0
     .tm 7 ev=\n[.ev] l=\n(.l
     .ev foo
     .tm 8 ev=\n[.ev] l=\n(.l
     .ll 2i
     .ev bar
     .tm 9 ev=\n[.ev] l=\n(.l
     .ev foo
     .tm 10 ev=\n[.ev] l=\n(.l
     .ev 7
     .tm 11 ev=\n[.ev] l=\n(.l
     .ll 1i
     .ev 7
     .tm 12 ev=\n[.ev] l=\n(.l
     .ev 9
     .ev 7
     .tm 13 ev=\n[.ev] l=\n(.l
     .ev
     .ev
     .tm 14 ev=\n[.ev] l=\n(.l
     .ev
     .ev
     .ev
     .ev
     .ev
     .tm 15 ev=\n[.ev] l=\n(.l
     .ev
     .tm 16 ev=\n[.ev] l=\n(.l
     .ev
     .tm 17 ev=\n[.ev] l=\n(.l
     .ev 1
     .tm 18 ev=\n[.ev] l=\n(.l
     .evc foo
     .tm 19 ev=\n[.ev] l=\n(.l
     .ev
     .evc 1
     .tm 20 ev=\n[.ev] l=\n(.l
     .ll 4i
     .evc 0
     .tm 21 ev=\n[.ev] l=\n(.l
     .evc nosuch
     .tm 22 ev=\n[.ev] l=\n(.l
     .evc 8
     .tm 23 ev=\n[.ev] l=\n(.l
     .evc 7
     .tm 24 ev=\n[.ev] l=\n(.l
     .ev (1+1)
     .tm 25 ev=\n[.ev] l=\n(.l
     .ev
     .ev 1x
     .tm 26 ev=\n[.ev] l=\n(.l
     .ev
     .tm 27 ev=\n[.ev] l=\n(.l
     .ev 72000
     .tm 27a ev=\n[.ev] l=\n(.l
     .ev -1
     .tm 28 ev=\n[.ev] l=\n(.l
     .ev 1
     .ev 2
     .tm 29 ev=\n[.ev] l=\n(.l
   The endings, after line 74, each from ev.tr's state, and so here in
   an order in which none changes what the next does:
     .do xflag 0, then .ev 1 and .tm p1 to p12 (no \n[.ev] without
       xflag): the push-down list is full at the 7th
     .ev (-1)
     .do xflag 0, .ev 3
     .ev 4, then .tm 30 ev=\n[.ev] l=\n(.l: environments 3 to 7
       have been made, as names or numbers (foo, bar, 7, 9, -1), and
       4 is not among them

   Where poroff does as groff does and the reference doesn't (PLAN.md,
   Phase 7.2, chunk 3; docs/user/differences.md), the expected files
   are poroff's, checked against groff 1.25.0 on Fedora, 2026-12-07:
   .evc 0 in environment 0 (line 53) leaves it as it is, so 21 to 23
   show its .ll 4i, 288000, where the reference copies its saved copy
   (360000), as groff does (#1a); the reference says nothing at an .ev
   with the push-down list empty (lines 13 and 43) or an .evc of an
   environment not there (lines 55 and 57), and groff and poroff say
   so (#3b); and the reference can't do .ev 4 at the end, 4 not having
   been used and being below 3 and the count of environments it has
   added (6, the second .ev 7 among them), where groff and poroff
   switch to a new environment 4 (#2a).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, RoffStrings, E := TroffEnv, M := TroffMsg;

CONST In = 72000;  (* units in an inch *)

VAR line: INTEGER;  (* the line of ev.tr being done *)

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line "); RoffDiag.Int(line);
  RoffDiag.String(", file ev.tr")
END Where;

PROCEDURE Tm(n: INTEGER; s: ARRAY OF CHAR);
VAR name: RoffStrings.String;
BEGIN
  line := n; name := E.Name();
  Out.String(s); Out.String(" ev="); Out.String(name^);
  Out.String(" l="); Out.Int(E.env.ll, 0); Out.Ln
END Tm;

(* what Ev did, r, if it isn't want *)
PROCEDURE Report(r, want: INTEGER);
BEGIN
  IF r # want THEN
    Out.String("FAIL - .ev at line "); Out.Int(line, 0);
    Out.String(" gave "); Out.Int(r, 0); Out.Ln
  END
END Report;

(* .ev n, which stops troff as want says *)
PROCEDURE EvStop(n, nxev: INTEGER; ext: BOOLEAN; want: INTEGER);
BEGIN
  line := n; Report(E.Ev(TRUE, nxev, NIL, ext), want)
END EvStop;

(* .ev n *)
PROCEDURE Ev(n, nxev: INTEGER; ext: BOOLEAN);
BEGIN
  EvStop(n, nxev, ext, E.Done)
END Ev;

(* .ev name *)
PROCEDURE EvN(n: INTEGER; name: ARRAY OF CHAR);
BEGIN
  line := n; Report(E.Ev(TRUE, 0, RoffStrings.New(name), TRUE), E.Done)
END EvN;

(* .ev alone *)
PROCEDURE Pop(n: INTEGER);
BEGIN
  line := n; Report(E.Ev(FALSE, 0, NIL, TRUE), E.Done)
END Pop;

PROCEDURE Evc(n, nxev: INTEGER);
BEGIN
  line := n; E.Evc(TRUE, nxev, NIL)
END Evc;

PROCEDURE EvcN(n: INTEGER; name: ARRAY OF CHAR);
BEGIN
  line := n; E.Evc(TRUE, 0, RoffStrings.New(name))
END EvcN;

PROCEDURE Ll(n, ll: INTEGER);
BEGIN
  line := n; E.env.ll := ll
END Ll;

PROCEDURE Run;
VAR i: INTEGER; s: ARRAY 4 OF CHAR;
BEGIN
  Tm(2, "1"); Ll(3, 5 * In); Ev(4, 1, TRUE); Tm(5, "2");
  Ll(6, 3 * In); Ev(7, 2, TRUE); Tm(8, "3");
  Pop(9); Tm(10, "4"); Pop(11); Tm(12, "5"); Pop(13); Tm(14, "6");
  Ev(15, 0, TRUE); Tm(16, "7");
  EvN(17, "foo"); Tm(18, "8"); Ll(19, 2 * In);
  EvN(20, "bar"); Tm(21, "9"); EvN(22, "foo"); Tm(23, "10");
  Ev(24, 7, TRUE); Tm(25, "11"); Ll(26, In); Ev(27, 7, TRUE);
  Tm(28, "12"); Ev(29, 9, TRUE); Ev(30, 7, TRUE); Tm(31, "13");
  Pop(32); Pop(33); Tm(34, "14");
  Pop(35); Pop(36); Pop(37); Pop(38); Pop(39); Tm(40, "15");
  Pop(41); Tm(42, "16"); Pop(43); Tm(44, "17");
  Ev(45, 1, TRUE); Tm(46, "18"); EvcN(47, "foo"); Tm(48, "19");
  Pop(49); Evc(50, 1); Tm(51, "20"); Ll(52, 4 * In);
  Evc(53, 0); Tm(54, "21");
  EvcN(55, "nosuch"); Tm(56, "22"); Evc(57, 8); Tm(58, "23");
  Evc(59, 7); Tm(60, "24");
  Ev(61, 2, TRUE); Tm(62, "25"); Pop(63);
  Ev(64, 1, TRUE); Tm(65, "26"); Pop(66); Tm(67, "27");
  Ev(68, 72000, TRUE); Tm(69, "27a");
  EvN(70, "-1"); Tm(71, "28"); Ev(72, 1, TRUE); Ev(73, 2, TRUE);
  Tm(74, "29");
  (* the endings *)
  i := 1;
  WHILE i <= 7 DO
    IF i < 7 THEN
      Ev(74 + 2 * i, 1, FALSE);
      s[0] := "p"; s[1] := CHR(ORD("0") + i); s[2] := 0X;
      Out.String(s); Out.Ln
    ELSE EvStop(74 + 2 * i, 1, FALSE, E.Cannot)
    END;
    INC(i)
  END;
  EvStop(75, -1, TRUE, E.CannotFlushed);
  EvStop(76, 3, FALSE, E.Cannot);
  Ev(75, 4, TRUE); Tm(76, "30")
END Run;

PROCEDURE Check(ok: BOOLEAN; s: ARRAY OF CHAR);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - ") END;
  Out.String(s); Out.Ln
END Check;

PROCEDURE Hand;
VAR h: E.Ints; l: E.Tchars; v: E.InLevs; name: RoffStrings.String;
BEGIN
  line := 0;
  (* in environment 1, a .hcode, a line begun and a \@{ *)
  Ev(0, 1, TRUE);
  NEW(h, 2); h[0] := 5; h[1] := 6; E.env.hcode := h; E.env.nhcode := 2;
  NEW(l, 4); E.env.line := l; E.env.lnsize := 4; E.env.linep := 2;
  E.env.nc := 1;
  NEW(v, 4); E.env.inlevp := v; E.env.ainlev := 4; E.env.ninlev := 1;
  E.env.un1 := 7 * In DIV 10; E.env.ll := 6 * In;
  Ev(0, 0, TRUE);
  Check((E.env.line = NIL) & (E.env.hcode = NIL), "lines kept apart");
  Evc(0, 1);
  Check((E.env.hcode # h) & (E.env.nhcode = 2) & (E.env.hcode[0] = 5)
    & (E.env.hcode[1] = 6), ".evc's own .hcode");
  E.env.hcode[0] := 9;
  Check((E.env.line = NIL) & (E.env.linep = 0) & (E.env.nc = 0)
    & (E.env.wordp = E.Nil) & (E.env.pendw = E.Nil), ".evc: no line");
  Check((E.env.inlevp = NIL) & (E.env.ninlev = 0) & (E.env.ainlev = 0),
    ".evc: no \@{ open");
  Check((E.env.un1 = -1) & (E.env.un = 0) & (E.env.nel = 6 * In),
    ".evc's setnel");
  name := E.Name();
  Check(name^ = "0", ".evc keeps the name");
  Ev(0, 1, TRUE);
  Check((E.env.hcode = h) & (h[0] = 5) & (E.env.line = l)
    & (E.env.linep = 2) & (E.env.ninlev = 1), "environment 1 as it was");
  Pop(0); Pop(0);
  Evc(0, -100);
  Check(E.env.ll = 6 * In, ".evc of no entry")
END Hand;

BEGIN
  RoffDiag.SetName("troff");
  M.where := Where;
  E.env.ll := 13 * In DIV 2; E.Start;
  Run;
  Hand
END TroffEnvTest.
