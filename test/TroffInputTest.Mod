MODULE TroffInputTest;
(* Tests of TroffInput: reading files, .so nested in a file and in a
   macro, with text after its name and nested past NSO, .lf, reading a
   macro's text, a macro calling itself at its end, request names long
   and short, and a file's bad bytes and control characters, with the
   line and file messages give, and the stack of macros after them.

   It writes the documents r.tr and a.tr below, with s1.tr, s2.tr and
   s3.tr, and reads them as troff -z r.tr a.tr does, with troff's main
   loop and the few requests they use done here, much simplified:
   .tm, .so, .lf, .de, .rn, .rm, .warn and .xflag (.do is the main
   loop's). Its expected messages are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-07), troff -z r.tr a.tr in
   C.UTF-8, which ends with status 2, but for the .tm of line 30 of
   a.tr: after the sequence F8 88 80 80 80 (200000H, which getch0
   refuses), the reference refuses every sequence too, being misled by
   the character it left in twc, so that "\303\251" gives two messages
   and "C)"; poroff reads it as é (decision 11, PLAN.md, Phase 7.3).
   And the line numbers after ".so s1.tr junk" are poroff's (#1a there):
   the reference counts that line's newline as s1.tr's, so its messages
   give s1.tr's lines one too high and a.tr's one too low.

   In the documents, "|" is a newline and "%XX" the byte XX.

     r.tr:                    a.tr:
     .do xflag 3              .do xflag 3
     .warn 16896              .warn 16896
     .de R                    .tm in a
     .tm r                    .zz
     .Z                       .so s1.tr
     .R                       .tm back in a
     ..                       .zz
     .de Z                    .de M
     .rn Z2 Z                 .tm in M
     ..                       .so s2.tr
     .de Z2                   .tm end of M
     .rn Z3 Z                 ..
     ..                       .M
     .de Z3                   .tm after M
     .zz                      .zz
     .rm R                    .so s1.tr junk
     ..                       .zz
     .R                       .lf 20 other.tr
     .zz                      .zz
     .tm end                  .tm bad %FF byte
                              .zz
     s1.tr:                   .tm bad %C3( seq
     .tm in s1                .tm two %C3%A9 ok
     .zz                      .nosuchrequest
     .so s2.tr                .tm ctl %01 and %0B and %7F and %04
     .zz                      .zz
                              .tm big %F8%88%80%80%80 then %C3%A9
     s2.tr:                   .so s3.tr
     .tm in s2                .tm never
     .zz
                              s3.tr:
                              .tm s3
                              .so s3.tr

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, UnixFiles, UnixErrors, C := TroffChars,
  I := TroffInput, Ma := TroffMacros, M := TroffMsg, N := TroffNames,
  E := TroffEnv;

VAR
  status: INTEGER;  (* what done was given *)
  xflag0: INTEGER;  (* the C's _xflag *)

PROCEDURE Write(name, s: ARRAY OF CHAR);
VAR buf: ARRAY 1024 OF CHAR; n, k, fd, done: LONGINT;
  err: UnixErrors.Error; ok: BOOLEAN;

  PROCEDURE Hex(c: CHAR): INTEGER;
  BEGIN
    IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
    RETURN ORD(c) - ORD("A") + 10
  END Hex;

BEGIN
  n := 0; k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "|" THEN buf[n] := 0AX
    ELSIF s[k] = "%" THEN
      buf[n] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2)
    ELSE buf[n] := s[k]
    END;
    INC(n); INC(k)
  END;
  ok := UnixFiles.OpenWrite(name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, n, done, err);
  ASSERT(ok & (done = n));
  UnixFiles.Close(fd)
END Write;

PROCEDURE Remove(name: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(name, err) THEN Out.String(err.text); Out.Ln END
END Remove;

(* The hooks *)

PROCEDURE Done(code: INTEGER);
BEGIN
  status := code
END Done;

(* hatoi, for a number of digits alone *)
PROCEDURE Hatoi(): INTEGER;
VAR i: C.Tchar; n: INTEGER;
BEGIN
  n := 0; i := I.Getch();
  WHILE (C.Cbits(i) >= ORD("0")) & (C.Cbits(i) <= ORD("9")) DO
    n := n * 10 + C.Cbits(i) - ORD("0"); i := I.Getch()
  END;
  I.ch := i;
  RETURN n
END Hatoi;

(* collect, for the arguments, which are dropped *)
PROCEDURE Collect;
VAR i: C.Tchar;
BEGIN
  INC(I.copyf);
  WHILE ~I.Skip(FALSE) DO
    REPEAT i := I.Getch() UNTIL I.nlflg OR (C.Cbits(i) = ORD(" "))
  END;
  DEC(I.copyf)
END Collect;

(* The requests *)

PROCEDURE Nop;
END Nop;

(* .tm: the rest of the line, a character from 80H as UTF-8 *)
PROCEDURE Tm;
VAR i: C.Tchar; j, n: INTEGER; buf: ARRAY 1024 OF CHAR;

  PROCEDURE Put(c: INTEGER);
  BEGIN
    buf[n] := CHR(c); INC(n)
  END Put;

BEGIN
  INC(I.lgf); INC(I.copyf);
  IF I.Skip(FALSE) THEN END;
  n := 0;
  LOOP
    i := I.Getch(); j := C.Cbits(i);
    IF i = 0AH THEN EXIT END;
    IF C.IsCopy(i) & (j >= 80H) THEN
      IF j < 800H THEN Put(0C0H + j DIV 40H)
      ELSE Put(0E0H + j DIV 1000H); Put(80H + j DIV 40H MOD 40H)
      END;
      Put(80H + j MOD 40H)
    ELSE Put(j MOD 100H)
    END
  END;
  RoffDiag.Start;
  FOR j := 0 TO n - 1 DO RoffDiag.Char(buf[j]) END;
  RoffDiag.Ln; RoffDiag.End;
  DEC(I.copyf); DEC(I.lgf)
END Tm;

(* .de: copyb, for text with no escapes, ended by ".." *)
PROCEDURE De;
VAR d: Ma.Def; i, j: C.Tchar; k, tailoff, savoff: INTEGER; bol: BOOLEAN;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN DEC(I.lgf); RETURN END;
  k := I.Getrq({0});
  IF (k = 0) OR ~Ma.Finds(k, TRUE, TRUE, {}, d) THEN
    DEC(I.lgf); RETURN
  END;
  I.Flushi; I.nlflg := FALSE;
  INC(I.copyf);
  tailoff := -1; bol := TRUE;
  LOOP
    i := I.Getch();
    IF bol & (C.Cbits(i) = ORD(".")) THEN
      j := I.Getch();
      IF C.Cbits(j) = ORD(".") THEN EXIT END;
      Ma.Put(d, i); i := j
    END;
    bol := C.Cbits(i) = 0AH;
    IF bol THEN tailoff := d.pos; I.nlflg := FALSE END;
    Ma.Put(d, i)
  END;
  DEC(I.copyf);
  savoff := d.pos; Ma.Put(d, ORD(".")); Ma.Put(d, ORD("."));
  d.pos := savoff; Ma.Put(d, 0);
  IF tailoff >= 0 THEN d.pos := tailoff; Ma.Put(d, C.With(0AH, C.TailBit)) END;
  Ma.Done(d, k, FALSE);
  DEC(I.lgf)
END De;

PROCEDURE Rn;
VAR i, j: INTEGER;
BEGIN
  INC(I.lgf);
  IF ~I.Skip(TRUE) THEN
    i := I.Getrq({});
    IF I.Skip(TRUE) THEN END;
    j := I.Getrq({0});
    Ma.Rename(i, j)
  END;
  DEC(I.lgf)
END Rn;

PROCEDURE Rm;
BEGIN
  INC(I.lgf);
  IF ~I.Skip(TRUE) THEN Ma.Remove(I.Getrq({1})) END;
  DEC(I.lgf)
END Rm;

PROCEDURE Warn;
BEGIN
  IF ~I.Skip(FALSE) THEN M.warn := Hatoi() END
END Warn;

PROCEDURE Xflag;
BEGIN
  IF ~I.Skip(TRUE) THEN xflag0 := Hatoi() MOD 4; I.xflag := xflag0 END
END Xflag;

(* troff's main loop, for requests and macros; a text line is read and
   dropped *)
PROCEDURE Loop;
VAR i: C.Tchar; j: INTEGER; b: BOOLEAN;
BEGIN
  LOOP
    I.xflag := xflag0;
    I.charf := FALSE; I.copyf := 0; I.lgf := 0; I.nflush := FALSE;
    I.nlflg := FALSE;
    I.bol := TRUE; i := I.Getch(); I.bol := FALSE;
    IF I.abandoned THEN EXIT END;
    j := C.Cbits(i);
    IF i = 0 THEN
    ELSIF (j = E.env.cc) OR (j = E.env.c2) THEN
      INC(I.copyf);
      REPEAT i := I.Getch(); j := C.Cbits(i)
      UNTIL (j # ORD(" ")) & (j # 9);
      I.ch := i;
      DEC(I.copyf);
      j := I.Getrq({2});
      IF (I.xflag # 0) & (j = C.Pair(ORD("d"), ORD("o"))) THEN
        I.xflag := 3; b := I.Skip(TRUE); j := I.Getrq({2})
      END;
      I.noschr := TRUE; b := I.Control(j, TRUE); I.noschr := FALSE;
      I.Flushi
    ELSE
      I.ch := i; I.Flushi
    END;
    IF I.abandoned THEN EXIT END
  END
END Loop;

BEGIN
  RoffDiag.SetName("troff");
  status := -1; xflag0 := 1;
  Write("r.tr", ".do xflag 3|.warn 16896|.de R|.tm r|.Z|.R|..|.de Z|.rn Z2 Z|..|.de Z2|.rn Z3 Z|..|.de Z3|.zz|.rm R|..|.R|.zz|.tm end|");
  Write("a.tr", ".do xflag 3|.warn 16896|.tm in a|.zz|.so s1.tr|.tm back in a|.zz|.de M|.tm in M|.so s2.tr|.tm end of M|..|.M|.tm after M|.zz|.so s1.tr junk|.zz|.lf 20 other.tr|.zz|.tm bad %FF byte|.zz|.tm bad %C3( seq|.tm two %C3%A9 ok|.nosuchrequest|.tm ctl %01 and %0B and %7F and %04|.zz|.tm big %F8%88%80%80%80 then %C3%A9|.so s3.tr|.tm never|");
  Write("s1.tr", ".tm in s1|.zz|.so s2.tr|.zz|");
  Write("s2.tr", ".tm in s2|.zz|");
  Write("s3.tr", ".tm s3|.so s3.tr|");
  Ma.AddRequest("ds", Nop); Ma.AddRequest("tm", Tm);
  Ma.AddRequest("so", I.CaseSo); Ma.AddRequest("lf", I.CaseLf);
  Ma.AddRequest("de", De); Ma.AddRequest("rn", Rn); Ma.AddRequest("rm", Rm);
  Ma.AddRequest("warn", Warn); Ma.AddRequest("xflag", Xflag);
  I.done := Done; I.hatoi := Hatoi; I.collect := Collect;
  I.AddFile("r.tr"); I.AddFile("a.tr");
  I.Init("ps");
  Loop;
  Out.String("status "); Out.Int(status, 0); Out.Ln;
  Remove("r.tr"); Remove("a.tr"); Remove("s1.tr"); Remove("s2.tr");
  Remove("s3.tr")
END TroffInputTest.
