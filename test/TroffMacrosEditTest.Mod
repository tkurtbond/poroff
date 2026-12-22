MODULE TroffMacrosEditTest;
(* Tests of TroffMacros' changes to a text in place, or made anew from
   it: .chop, .substring, .index, the entry of a diversion, and these
   and .am, .rn and .rm done to a macro while it is being read. It does
   what troff does for the document e.tr, below, whose .tm lines (in
   TroffMacrosEditTest.expected) and messages (in .errors) are the
   reference troff's (191015-2e9b0c6, on Fedora, 2026-12-07), run as
   troff -z e.tr, but for what the user chose (PLAN.md, Phase 7.2,
   chunk 2): .index finds aab at 1 in aaab and aaabaab, where the
   reference finds none and 4 (#1a), and .da x at line 69 is watched,
   "di: diversion x redefined to """ at line 70, where the reference
   says nothing (#2a). Then .unformat and .asciify are checked against
   what caseunformat makes of a diversion built by hand.

   The macros R to R8 are read through a Reader by a small interpreter
   of the few requests in them, so that what they read is what the
   requests left in the text. A line read to the text's 0 with no
   newline ends there: in troff the newline of the empty line after
   the second .R3 ends it.

     .do xflag 3
     .ds s abcdef
     .chop s
     .tm s=[\*s]
     .ds e
     .chop e
     .tm e=[\*e]
     .chop nothere
     .warn mac
     .chop nothere
     .de m
     line one
     ..
     .chop m
     .tm m=[\*m]
     .ds t 0123456789
     .substring t 2 4
     .tm 2 4=[\*t]
       (and so on, .ds t 0123456789 before each, for -3, 5 2, -20 2,
       -20 -15, 12, 12 15 and 3 3; from line 16 to line 39)
     .substring nothere 1
     .ds t 0123456789
     .index n t 345
     .tm 345=\nn
     .index n t 99
     .tm 99=\nn
     .index n t
     .tm none=\nn
     .index n t "
     .tm empty=\nn
     .index n t "9
     .tm quoted=\nn
     .ds t aaab
     .index n t aab
     .tm aab=\nn
     .ds t aaabaab
     .index n t aab
     .tm aab2=\nn
     .index n nothere x
     .watch w
     .ds w abc
     .substring w 1
     .chop w
     .als wa w
     .substring wa 0 0
     .tm w=[\*w] wa=[\*[wa]]
     .watch x
     .di x
     .di
     .da x
     .di
     .di x
     .di
     .de R
     .tm R1
     .am R XX
     .tm R-appended
     .XX
     .tm R2
     ..
     .R
     .de R3
     .chop R3
     .chop R3
     .tm R3-end
     .
     ..
     .R3
     .R3

     .de R4
     .substring R4 0 5
     .tm R4-2
     ..
     .R4
     .tm R4=[\*[R4]]
     .de R6
     .rn R6 R7
     .tm R6-2
     ..
     .R6
     .R7
     .de R8
     .rm R8
     .tm R8-2
     ..
     .R8
     .tm end

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, C := TroffChars, Ma := TroffMacros, M := TroffMsg,
  N := TroffNames;

CONST
  Max = 128;  (* the longest line read from a macro *)

TYPE
  Line = ARRAY Max OF CHAR;

VAR
  line: INTEGER;  (* the line of e.tr being done *)
  cur: Line;  (* the macro being read, or "" *)

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line "); RoffDiag.Int(line);
  RoffDiag.String(", file e.tr")
END Where;

(* stackdump, in a macro *)
PROCEDURE Stack;
BEGIN
  IF cur # "" THEN
    RoffDiag.Start; RoffDiag.String(cur); RoffDiag.Char(" "); RoffDiag.Ln;
    RoffDiag.End
  END
END Stack;

PROCEDURE Rq(n: INTEGER; rq: ARRAY OF CHAR);
BEGIN
  line := n; N.lastrq := N.Make(rq)
END Rq;

(* the tchar copy mode reads for the character s[k]: "|" for a
   newline *)
PROCEDURE Ch(s: ARRAY OF CHAR; k: INTEGER): C.Tchar;
BEGIN
  IF s[k] = "|" THEN RETURN 0AH END;
  RETURN ORD(s[k])
END Ch;

(* .de of name with the text s, by copyb, as TroffMacrosTest's De *)
PROCEDURE De(name, s: ARRAY OF CHAR);
VAR d: Ma.Def; i, k, savoff, tailoff: INTEGER;
BEGIN
  i := N.Make(name);
  IF Ma.Finds(i, TRUE, TRUE, {}, d) THEN
    tailoff := -1; k := 0;
    WHILE s[k] # 0X DO
      IF s[k] = "|" THEN tailoff := d.pos END;
      Ma.Put(d, Ch(s, k)); INC(k)
    END;
    savoff := d.pos; Ma.Put(d, ORD(".")); Ma.Put(d, ORD("."));
    d.pos := savoff; Ma.Put(d, 0);
    IF tailoff >= 0 THEN
      d.pos := tailoff; Ma.Put(d, C.With(0AH, C.TailBit))
    END;
    Ma.Done(d, i, FALSE)
  END
END De;

(* .ds of name with the text s, by copys *)
PROCEDURE Ds(name, s: ARRAY OF CHAR);
VAR d: Ma.Def; i, k: INTEGER;
BEGIN
  i := N.Make(name);
  IF Ma.Finds(i, TRUE, FALSE, {}, d) THEN
    k := 0;
    WHILE s[k] # 0X DO Ma.Put(d, Ch(s, k)); INC(k) END;
    Ma.Put(d, 0);
    Ma.Done(d, i, TRUE)
  END
END Ds;

(* \*name: the text to its 0 *)
PROCEDURE Str(name: ARRAY OF CHAR);
VAR p: Ma.Macro; k: INTEGER;
BEGIN
  p := Ma.FindMn(N.Make(name));
  IF (p # NIL) & (p.body # NIL) THEN
    k := 0;
    WHILE p.body.c[k] # 0 DO Out.Char(CHR(C.Cbits(p.body.c[k]))); INC(k) END
  END
END Str;

(* .tm s[\*name] *)
PROCEDURE Tm(s, name: ARRAY OF CHAR);
BEGIN
  Out.String(s); Out.Char("["); Str(name); Out.Char("]"); Out.Ln
END Tm;

(* .ds t 0123456789, .substring t n1 n2, .tm *)
PROCEDURE Sub(n: INTEGER; s: ARRAY OF CHAR; n1, n2: INTEGER);
BEGIN
  Rq(n, "ds"); Ds("t", "0123456789");
  Rq(n + 1, "substring"); Ma.Substring(N.Make("t"), n1, n2);
  Out.String(s); Out.Char("="); Tm("", "t")
END Sub;

(* .index n t s, with s's characters, or none if ns < 0, and .tm *)
PROCEDURE Index(n: INTEGER; s: ARRAY OF CHAR; ns: INTEGER;
  tm: ARRAY OF CHAR);
VAR a: ARRAY 8 OF INTEGER; k, r: INTEGER;
BEGIN
  Rq(n, "index");
  FOR k := 0 TO ns - 1 DO a[k] := ORD(s[k]) END;
  IF Ma.Index(N.Make("t"), a, ns, r) THEN
    Out.String(tm); Out.Char("="); Out.Int(r, 0); Out.Ln
  END
END Index;

(* A line of r's text, to its newline or 0, less them; FALSE at the
   end *)
PROCEDURE ReadLine(VAR r: Ma.Reader; VAR s: Line): BOOLEAN;
VAR c: C.Tchar; k: INTEGER;
BEGIN
  k := 0; c := Ma.Read(r);
  IF c = 0 THEN RETURN FALSE END;
  WHILE (c # 0) & (C.Cbits(c) # 0AH) DO
    s[k] := CHR(C.Cbits(c)); INC(k); c := Ma.Read(r)
  END;
  s[k] := 0X;
  RETURN TRUE
END ReadLine;

(* The word of s from k on, past the spaces before it *)
PROCEDURE Word(s: Line; VAR k: INTEGER; VAR w: Line);
VAR j: INTEGER;
BEGIN
  WHILE s[k] = " " DO INC(k) END;
  j := 0;
  WHILE (s[k] # 0X) & (s[k] # " ") DO w[j] := s[k]; INC(j); INC(k) END;
  w[j] := 0X
END Word;

PROCEDURE Int(w: Line): INTEGER;
VAR k, n: INTEGER;
BEGIN
  k := 0; n := 0;
  WHILE w[k] # 0X DO n := n * 10 + ORD(w[k]) - ORD("0"); INC(k) END;
  RETURN n
END Int;

(* s, with t after it *)
PROCEDURE Strings(VAR s: Line; t: Line);
VAR j, k: INTEGER;
BEGIN
  j := 0; WHILE s[j] # 0X DO INC(j) END;
  k := 0; WHILE t[k] # 0X DO s[j] := t[k]; INC(j); INC(k) END;
  s[j] := 0X
END Strings;

(* .am name end, in a macro: copyb from r, to the line .end *)
PROCEDURE Am(VAR r: Ma.Reader; name, end: Line);
VAR d: Ma.Def; i, k, tailoff: INTEGER; s, e: Line;
BEGIN
  i := N.Make(name); e := "."; Strings(e, end);
  IF Ma.Finds(i, TRUE, TRUE, {Ma.Append}, d) THEN
    tailoff := -1;
    WHILE ReadLine(r, s) & (s # e) DO
      k := 0;
      WHILE s[k] # 0X DO Ma.Put(d, ORD(s[k])); INC(k) END;
      tailoff := d.pos; Ma.Put(d, 0AH)
    END;
    Ma.Put(d, 0);
    IF tailoff >= 0 THEN
      d.pos := tailoff; Ma.Put(d, C.With(0AH, C.TailBit))
    END;
    Ma.Done(d, i, FALSE)
  END;
  Ma.NoSuch(N.Make(end))  (* .end is called, and isn't there *)
END Am;

(* Calls the macro name, reading it line by line *)
PROCEDURE Call(name: ARRAY OF CHAR);
VAR r: Ma.Reader; p: Ma.Macro; s, rq, a, b: Line; k: INTEGER;
  save: Line;
BEGIN
  p := Ma.FindMn(N.Make(name));
  IF p = NIL THEN Ma.NoSuch(N.Make(name)); RETURN END;
  save := cur; COPY(name, cur);
  Ma.Open(r, p);
  WHILE ReadLine(r, s) DO
    k := 1; Word(s, k, rq); N.lastrq := N.Make(rq);
    IF rq = "tm" THEN
      WHILE s[k] = " " DO INC(k) END;
      WHILE s[k] # 0X DO Out.Char(s[k]); INC(k) END;
      Out.Ln
    ELSIF rq = "chop" THEN Word(s, k, a); Ma.Chop(N.Make(a))
    ELSIF rq = "substring" THEN
      Word(s, k, a); Word(s, k, rq); Word(s, k, b);
      Ma.Substring(N.Make(a), Int(rq), Int(b))
    ELSIF rq = "rn" THEN
      Word(s, k, a); Word(s, k, b); Ma.Rename(N.Make(a), N.Make(b))
    ELSIF rq = "rm" THEN Word(s, k, a); Ma.Remove(N.Make(a))
    ELSIF rq = "am" THEN Word(s, k, a); Word(s, k, b); Am(r, a, b)
    END
  END;
  Ma.Close(r);
  cur := save
END Call;

PROCEDURE Run;
VAR d: Ma.Def; i, n: INTEGER; none: ARRAY 1 OF INTEGER;
BEGIN
  Rq(2, "ds"); Ds("s", "abcdef");
  Rq(3, "chop"); Ma.Chop(N.Make("s"));
  Tm("s=", "s");
  Rq(5, "ds"); Ds("e", "");
  Rq(6, "chop"); Ma.Chop(N.Make("e"));
  Tm("e=", "e");
  Rq(8, "chop"); Ma.Chop(N.Make("nothere"));
  M.warn := M.WarnMac;
  Rq(10, "chop"); Ma.Chop(N.Make("nothere"));
  Rq(13, "de"); De("m", "line one|");
  Rq(14, "chop"); Ma.Chop(N.Make("m"));
  Tm("m=", "m");
  Sub(16, "2 4", 2, 4);
  Sub(19, "-3", -3, -1);
  Sub(22, "5 2", 5, 2);
  Sub(25, "-20 2", -20, 2);
  Sub(28, "-20 -15", -20, -15);
  Sub(31, "12", 12, -1);
  Sub(34, "12 15", 12, 15);
  Sub(37, "3 3", 3, 3);
  Rq(40, "substring"); Ma.Substring(N.Make("nothere"), 1, -1);
  Rq(41, "ds"); Ds("t", "0123456789");
  Index(42, "345", 3, "345");
  Index(44, "99", 2, "99");
  Index(46, "", -1, "none");
  Index(48, "", 0, "empty");
  Index(50, "9", 1, "quoted");
  Rq(52, "ds"); Ds("t", "aaab");
  Index(53, "aab", 3, "aab");
  Rq(55, "ds"); Ds("t", "aaabaab");
  Index(56, "aab", 3, "aab2");
  Rq(58, "index"); i := N.Make("nothere");
  IF Ma.Index(i, none, 0, n) THEN Out.String("nothere?"); Out.Ln END;
  Rq(59, "watch"); Ma.Watch(N.Make("w"), TRUE);
  Rq(60, "ds"); Ds("w", "abc");
  Rq(61, "substring"); Ma.Substring(N.Make("w"), 1, -1);
  Rq(62, "chop"); Ma.Chop(N.Make("w"));
  Rq(63, "als"); Ma.Alias(N.Make("wa"), N.Make("w"));
  Rq(64, "substring"); Ma.Substring(N.Make("wa"), 0, 0);
  Out.String("w=["); Str("w"); Out.String("] wa=["); Str("wa");
  Out.Char("]"); Out.Ln;
  (* a diversion's end writes its 0, and casedi watches its entry *)
  Rq(66, "watch"); Ma.Watch(N.Make("x"), TRUE);
  i := N.Make("x");
  Rq(67, "di");
  IF Ma.Diversion(i, FALSE, d) THEN
    Rq(68, "di"); Ma.EndDiversion(d, i)
  END;
  (* appended to, it is watched at the end (#2a) *)
  Rq(69, "da");
  IF Ma.Diversion(i, TRUE, d) THEN Rq(70, "di"); Ma.EndDiversion(d, i) END;
  Rq(71, "di");
  IF Ma.Diversion(i, FALSE, d) THEN
    Rq(72, "di"); Ma.EndDiversion(d, i)
  END;
  Rq(79, "de"); De("R", ".tm R1|.am R XX|.tm R-appended|.XX|.tm R2|");
  Rq(80, "R"); Call("R");
  Rq(86, "de"); De("R3", ".chop R3|.chop R3|.tm R3-end|.|");
  Rq(87, "R3"); Call("R3");
  Rq(88, "R3"); Call("R3");
  Rq(93, "de"); De("R4", ".substring R4 0 5|.tm R4-2|");
  Rq(94, "R4"); Call("R4");
  Out.String("R4="); Tm("", "R4");
  Rq(99, "de"); De("R6", ".rn R6 R7|.tm R6-2|");
  Rq(100, "R6"); Call("R6");
  Rq(101, "R7"); Call("R7");
  Rq(105, "de"); De("R8", ".rm R8|.tm R8-2|");
  Rq(106, "R8"); Call("R8");
  Out.String("end"); Out.Ln
END Run;

(* .unformat and .asciify, worked out by hand from caseunformat: a
   diversion's tchars, as the formatter would leave them *)

PROCEDURE Lig(f, m: INTEGER): Ma.Codes;
VAR c: Ma.Codes;
BEGIN
  c := NIL;
  IF (f = 2) & (m = 200) THEN
    NEW(c, 3); c[0] := ORD("f"); c[1] := ORD("i"); c[2] := 0
  END;
  RETURN c
END Lig;

PROCEDURE CharOut(i: INTEGER): C.Tchar;
BEGIN
  IF i = 3 THEN RETURN ORD("Z") END;
  RETURN 0
END CharOut;

PROCEDURE Trin(c: INTEGER): INTEGER;
BEGIN
  IF c = ORD("a") THEN RETURN ORD("A") END;
  RETURN 0
END Trin;

PROCEDURE Fs(c: C.Tchar; f, s: INTEGER): C.Tchar;
BEGIN
  RETURN C.SetSbits(C.SetFbits(c, f), s)
END Fs;

(* Makes the diversion name of the tchars t[0..n-1] *)
PROCEDURE Divert(name: ARRAY OF CHAR; t: ARRAY OF C.Tchar; n: INTEGER);
VAR d: Ma.Def; k: INTEGER;
BEGIN
  IF Ma.Diversion(N.Make(name), FALSE, d) THEN
    FOR k := 0 TO n - 1 DO Ma.Put(d, t[k]) END;
    Ma.EndDiversion(d, N.Make(name))
  END
END Divert;

(* name's text against t[0..n-1] *)
PROCEDURE Check(name: ARRAY OF CHAR; t: ARRAY OF C.Tchar; n: INTEGER);
VAR p: Ma.Macro; k: INTEGER;
BEGIN
  p := Ma.FindMn(N.Make(name)); k := 0;
  WHILE (k < n) & (p.body.c[k] = t[k]) DO INC(k) END;
  IF (k = n) & (p.body.c[n] = 0) THEN Out.String("ok   - ")
  ELSE Out.String("FAIL - ")
  END;
  Out.String(name); Out.Ln
END Check;

PROCEDURE Unformat;
VAR t, u, a: ARRAY 24 OF C.Tchar; n: INTEGER;
BEGIN
  Ma.ligature := Lig; Ma.charOut := CharOut; Ma.trin := Trin;
  t[0] := Fs(ORD("a"), 2, 5);
  t[1] := C.With(Fs(C.WordSp, 2, 0), C.AdjBit);  (* adjusted *)
  t[2] := C.WordSp; t[3] := C.With(12, C.Mot);  (* and its width *)
  t[4] := C.With(C.With(7, C.Mot), C.AdjBit);
  t[5] := C.With(9, C.Mot);
  t[6] := C.With(Fs(200, 2, 0), C.AutoLig);  (* fi *)
  t[7] := C.Presc;
  t[8] := Fs(C.XFunc, C.FldMark, 0);
  t[9] := Fs(C.XFunc, C.FldMark, ORD("|"));
  t[10] := Fs(C.XFunc, C.LetSp, 0);
  (* b-, hyphenated, then c on the next line *)
  t[11] := ORD("b"); t[12] := ORD("-"); t[13] := Fs(C.XFunc, C.Hyphed, 0);
  t[14] := 0AH; t[15] := ORD("c");
  t[16] := Fs(C.XFunc, C.Char, 3);
  t[17] := Fs(C.Slant, 2, 4);
  t[18] := ORD("a");
  n := 19;
  Rq(0, "di"); Divert("y", t, n); Divert("x", t, n);
  Rq(0, "unformat"); Ma.Unformat(N.Make("y"), FALSE);
  u[0] := t[0]; u[1] := Fs(ORD(" "), 2, 0); u[2] := t[5]; u[3] := t[6];
  u[4] := ORD("\"); u[5] := ORD("e"); u[6] := ORD("|"); u[7] := ORD("b");
  u[8] := ORD("c"); u[9] := t[16]; u[10] := t[17]; u[11] := ORD("a");
  Check("y", u, 12);
  Rq(0, "asciify"); Ma.Unformat(N.Make("x"), TRUE);
  a[0] := ORD("A"); a[1] := ORD(" "); a[2] := t[5]; a[3] := ORD("f");
  a[4] := ORD("i"); a[5] := ORD("\"); a[6] := ORD("e"); a[7] := ORD("|");
  a[8] := ORD("b"); a[9] := ORD("c"); a[10] := ORD("Z");
  (* a slant keeps its other bits, and isn't looked up in trintab *)
  a[11] := t[17]; a[12] := ORD("A");
  Check("x", a, 13)
END Unformat;

BEGIN
  RoffDiag.SetName("troff");
  line := 0; cur := "";
  M.where := Where; M.stack := Stack;
  Run;
  Unformat
END TroffMacrosEditTest.
