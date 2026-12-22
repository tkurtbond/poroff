MODULE TroffRegsRrTest;
(* Tests of TroffRegs's removing, renaming and aliasing of registers:
   .rr, .rnn and .aln, at the top and in a macro, with its local
   registers (.lnr), as TroffRegsReqTest does. The first part does what
   troff does for the document rr.tr, below; its expected .tm lines
   and messages are the reference troff's (191015-2e9b0c6, on Fedora,
   2026-12-07). The second part does what the reference gets wrong,
   as the user chose (PLAN.md, Phase 7.1, #1a, #2a, #3a, and .rr of an
   alias): its expected lines, after "--", are groff 1.25.0's where
   groff has the requests, and otherwise were worked out by hand.

     .do xflag 3
     .nr a 1
     .nr b 2
     .watchn a b
     .rr a
     .tm a=\na b=\nb
     .rnn b c
     .tm b=\nb c=\nc
     .nr d 4 1
     .aln e d
     .watchn e
     .aln f d
     .tm d=\n+d e=\ne f=\n+f
     .rr d
     .tm e=\ne f=\nf d=\nd
     .rr e f
     .tm e=\ne f=\nf
     .aln w .warn
     .tm w=\nw
     .warn reg
     .rnn zz yy
     .aln x zz
     .rr zz
     .tm w=\nw
     .nr g 7
     .de M
     .lnr l 3
     .aln m l
     .tm m=\\nm
     .aln n g
     .tm n=\\nn
     .rr m
     .tm l=\\nl
     .lnr p 8
     .watchn p
     .rnn p q
     .tm q=\\nq
     ..
     .M
     .tm g=\ng

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, M := TroffMsg, N := TroffNames, R := TroffRegs;

VAR
  line: INTEGER;  (* the line of rr.tr being done *)
  t: R.Chars;  (* the .tm line being made *)
  macro: R.Table;  (* the table of the macro being read, or NIL *)

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line "); RoffDiag.Int(line);
  RoffDiag.String(", file rr.tr")
END Where;

(* stackdump, in the macro M *)
PROCEDURE Stack;
BEGIN
  IF macro # NIL THEN
    RoffDiag.Start; RoffDiag.String("M "); RoffDiag.Ln; RoffDiag.End
  END
END Stack;

PROCEDURE Frame(): R.Table;
BEGIN
  RETURN macro
END Frame;

PROCEDURE Rq(n: INTEGER; rq: ARRAY OF CHAR);
BEGIN
  line := n; N.lastrq := N.Make(rq); R.Clean(t)
END Rq;

PROCEDURE S(s: ARRAY OF CHAR);
BEGIN
  R.PutString(t, s)
END S;

PROCEDURE Nr(name: ARRAY OF CHAR; f: INTEGER);
BEGIN
  R.Interpolate(N.Make(name), f, t)
END Nr;

PROCEDURE Tm;
VAR i: INTEGER;
BEGIN
  FOR i := 0 TO t.n - 1 DO Out.Char(CHR(t.c[i])) END;
  Out.Ln
END Tm;

(* .nr name val inc, or .lnr if local *)
PROCEDURE Set(name: ARRAY OF CHAR; val, inc: INTEGER; local: BOOLEAN);
VAR p: R.Reg;
BEGIN
  p := R.NrReg(N.Make(name), local);
  R.SetValue(p, val, 0, FALSE); R.SetInc(p, inc, 0, FALSE);
  R.Watched(p)
END Set;

PROCEDURE Rr(name: ARRAY OF CHAR);
BEGIN
  R.Remove(N.Make(name))
END Rr;

PROCEDURE Rnn(a, b: ARRAY OF CHAR);
BEGIN
  R.Rename(N.Make(a), N.Make(b))
END Rnn;

PROCEDURE Aln(a, b: ARRAY OF CHAR);
BEGIN
  R.Alias(N.Make(a), N.Make(b))
END Aln;

PROCEDURE Watch(name: ARRAY OF CHAR);
BEGIN
  R.SetWatch(N.Make(name), TRUE)
END Watch;

(* the reference's document *)
PROCEDURE Reference;
BEGIN
  Rq(2, "nr"); Set("a", 1, 0, FALSE);
  Rq(3, "nr"); Set("b", 2, 0, FALSE);
  Rq(4, "watchn"); Watch("a"); Watch("b");
  Rq(5, "rr"); Rr("a");
  Rq(6, "tm"); S("a="); Nr("a", 0); S(" b="); Nr("b", 0); Tm;
  Rq(7, "rnn"); Rnn("b", "c");
  Rq(8, "tm"); S("b="); Nr("b", 0); S(" c="); Nr("c", 0); Tm;
  Rq(9, "nr"); Set("d", 4, 1, FALSE);
  Rq(10, "aln"); Aln("e", "d");
  Rq(11, "watchn"); Watch("e");
  Rq(12, "aln"); Aln("f", "d");
  Rq(13, "tm"); S("d="); Nr("d", 1); S(" e="); Nr("e", 0);
  S(" f="); Nr("f", 1); Tm;
  Rq(14, "rr"); Rr("d");
  Rq(15, "tm"); S("e="); Nr("e", 0); S(" f="); Nr("f", 0);
  S(" d="); Nr("d", 0); Tm;
  Rq(16, "rr"); Rr("e"); Rr("f");
  Rq(17, "tm"); S("e="); Nr("e", 0); S(" f="); Nr("f", 0); Tm;
  Rq(18, "aln"); Aln("w", ".warn");
  Rq(19, "tm"); S("w="); Nr("w", 0); Tm;
  M.warn := M.WarnReg;
  Rq(21, "rnn"); Rnn("zz", "yy");
  Rq(22, "aln"); Aln("x", "zz");
  Rq(23, "rr"); Rr("zz");
  Rq(24, "tm"); S("w="); Nr("w", 0); Tm;
  Rq(25, "nr"); Set("g", 7, 0, FALSE);
  macro := R.NewTable(); line := 39;
  N.lastrq := N.Make("lnr"); Set("l", 3, 0, TRUE);
  N.lastrq := N.Make("aln"); Aln("m", "l");
  Rq(39, "tm"); S("m="); Nr("m", 0); Tm;
  N.lastrq := N.Make("aln"); Aln("n", "g");
  Rq(39, "tm"); S("n="); Nr("n", 0); Tm;
  N.lastrq := N.Make("rr"); Rr("m");
  Rq(39, "tm"); S("l="); Nr("l", 0); Tm;
  N.lastrq := N.Make("lnr"); Set("p", 8, 0, TRUE);
  N.lastrq := N.Make("watchn"); Watch("p");
  N.lastrq := N.Make("rnn"); Rnn("p", "q");
  Rq(39, "tm"); S("q="); Nr("q", 0); Tm;
  macro := NIL;
  Rq(40, "tm"); S("g="); Nr("g", 0); Tm
END Reference;

(* what the reference gets wrong *)
PROCEDURE Fixed;
VAR free: INTEGER;
BEGIN
  M.warn := 0; line := 0;
  Out.String("--"); Out.Ln;
  (* #1a: a and ea share a hash chain; the reference looks for ever *)
  Set("a", 1, 0, FALSE); Set("ea", 2, 0, FALSE); Rnn("ea", "zz");
  R.Clean(t); S("a="); Nr("a", 0); S(" zz="); Nr("zz", 0);
  S(" ea="); Nr("ea", 0); Tm;
  (* an alias of a register renamed names it still: the reference's
     names a freed slot, and gives 0 *)
  Set("h", 5, 0, FALSE); Aln("i", "h"); Rnn("h", "j");
  R.Clean(t); S("i="); Nr("i", 0); S(" j="); Nr("j", 0);
  S(" h="); Nr("h", 0); Tm;
  (* a renaming to itself, which the reference takes as removing *)
  Set("k", 4, 0, FALSE); Rnn("k", "k");
  R.Clean(t); S("k="); Nr("k", 0); Tm;
  (* #2a: a local alias of a global; the reference reads past the
     macro's table, and gives 0 *)
  Set("g", 7, 0, FALSE);
  macro := R.NewTable();
  Set("s", 1, 0, TRUE); Aln("s", "g");
  R.Clean(t); S("s="); Nr("s", 0); Tm;
  (* #3a: removing a local alias leaves the global of its name; the
     reference clears the global *)
  Set("y", 3, 0, FALSE); Set("u", 9, 0, TRUE); Aln("y", "u");
  R.Clean(t); S("y="); Nr("y", 0); Tm;
  Rr("y");
  R.Clean(t); S("y="); Nr("y", 0); S(" u="); Nr("u", 0); Tm;
  macro := NIL;
  R.Clean(t); S("y="); Nr("y", 0); Tm;
  (* .rr of an alias takes a link from its register, so the register,
     once removed, frees its slot; the reference's keeps it *)
  free := R.Free();
  Set("v", 1, 0, FALSE); Aln("x2", "v"); Rr("x2"); Rr("v");
  Out.String("free "); Out.Int(R.Free() - free, 0); Out.Ln;
  Set("v", 1, 0, FALSE); Aln("x2", "v"); Rr("v"); Rr("x2");
  Out.String("free "); Out.Int(R.Free() - free, 0); Out.Ln;
  (* an alias made anew lets go of what it named *)
  Set("v", 1, 0, FALSE); Set("v2", 2, 0, FALSE);
  Aln("x2", "v"); Aln("x2", "v2"); Rr("v"); Rr("x2"); Rr("v2");
  Out.String("free "); Out.Int(R.Free() - free, 0); Out.Ln
END Fixed;

BEGIN
  RoffDiag.SetName("troff");
  M.where := Where; M.stack := Stack; R.frame := Frame; macro := NIL;
  Reference;
  Fixed
END TroffRegsRrTest.
