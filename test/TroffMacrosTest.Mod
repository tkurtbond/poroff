MODULE TroffMacrosTest;
(* Tests of TroffMacros: defining, appending to, renaming, removing,
   aliasing and watching macros and strings, at the top and in a macro
   with its local ones, and .pm. The first part does what troff does
   for the document m.tr, below; its expected .tm lines and messages
   are the reference troff's (191015-2e9b0c6, on Fedora, 2026-12-07),
   run as troff -z m.tr. The second part, after "--", does what the
   reference gets wrong, worked out by hand; and, as the user chose
   (PLAN.md, Phase 7.2, #2a), the messages of .as at lines 11 and 65
   give the whole new text, where the reference's give the old.

   Each definition is made as casede makes it, with the text as copyb
   and copys put it: copyb puts the ".." that ends the text, and then
   a 0 over its first ".", and marks the last newline with TAILBIT.
   troff defines .T twice as it starts, so the first slot after the
   requests is free again, and taken by the first definition; this
   does the same, after entering 212 requests, as troff does.

     .do xflag 3
     .watchlength 40
     .de xx
     hello	world
     ..
     .watch xx s
     .de xx
     second	line of text that is rather long indeed
     ..
     .ds s ab
     .as s cd
     .tm s=[\*s]
     .am xx
     more
     ..
     .watchlength 5
     .de xx
     short
     ..
     .watchlength 30
     .als y xx
     .als z s
     .watch z
     .ds z new
     .tm s=[\*s] z=[\*z]
     .pm
     .rn y w
     .rm z
     .pm
     .rm s
     .pm
     .rn nothere q
     .als a nothere
     .warn mac
     .rn nothere q
     .als a nothere
     .rm w
     .pm
     .de long
     0123456789012345678901234567890123456789012345678901234567890
     0123456789012345678901234567890123456789012345678901234567890
     ..
     .de long2
     0123456789012345678901234567890123456789012345678901234567890
     012345678901234567890123456789012345678901234567890123456789
     ..
     .ds st (128 digits)
     .ds st2 (127 digits)
     .pm
     .rm long long2 st st2
     .de M
     .lds l loc
     .tm l=[\\*l]
     .de l END
     x
     .END
     .als k l
     .watch k
     .as l more
     .tm k=[\\*k]
     .pm
     .rm M
     .tm still
     ..
     .M
     .tm l=[\*l] k=[\*k]
     .als p p
     .de p
     in p
     ..
     .als p p
     .pm
     .watch new1
     .de new1
     n
     ..
     .watch u
     .ds u aéb

   The tabs in the text are tabs. Every message from line 65 on but
   the first has "; page 1": the x in .de l END, refused, is text.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, C := TroffChars, Ma := TroffMacros, M := TroffMsg,
  N := TroffNames;

CONST
  Requests = 212;  (* initcontab's 90 and longrequests' 122 *)

VAR
  line: INTEGER;  (* the line of m.tr being done *)
  page: BOOLEAN;  (* if the page has begun *)
  inM: BOOLEAN;  (* if the macro M is being read *)
  macro: Ma.Table;  (* M's local macros, or NIL *)

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line "); RoffDiag.Int(line);
  RoffDiag.String(", file m.tr");
  IF page THEN RoffDiag.String("; page 1") END
END Where;

(* stackdump, in the macro M *)
PROCEDURE Stack;
BEGIN
  IF inM THEN
    RoffDiag.Start; RoffDiag.String("M "); RoffDiag.Ln; RoffDiag.End
  END
END Stack;

PROCEDURE Local(create: BOOLEAN; VAR t: Ma.Table): BOOLEAN;
BEGIN
  IF inM & create & (macro = NIL) THEN macro := Ma.NewTable() END;
  t := macro;
  RETURN inM
END Local;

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

(* .de or .am (Append) of name, how, with the text s, by copyb, which
   reads on to the line of the .., where casede's messages are *)
PROCEDURE De(name, s: ARRAY OF CHAR; how: SET);
VAR d: Ma.Def; i, k, savoff, tailoff: INTEGER; tailc: C.Tchar;
BEGIN
  i := N.Make(name);
  IF Ma.Finds(i, TRUE, TRUE, how, d) THEN
    tailoff := -1; tailc := 0; k := 0;
    WHILE s[k] # 0X DO
      IF s[k] = "|" THEN
        tailoff := d.pos; tailc := Ch(s, k);
        IF ~inM THEN INC(line) END
      END;
      Ma.Put(d, Ch(s, k)); INC(k)
    END;
    IF ~inM THEN INC(line) END;  (* the .. *)
    savoff := d.pos; Ma.Put(d, ORD(".")); Ma.Put(d, ORD("."));
    d.pos := savoff; Ma.Put(d, 0);
    IF tailoff >= 0 THEN
      d.pos := tailoff; Ma.Put(d, C.With(tailc, C.TailBit))
    END;
    Ma.Done(d, i, FALSE)
  END
END De;

(* .ds or .as (Append) of name, how, with the text s, by copys *)
PROCEDURE Ds(name, s: ARRAY OF CHAR; how: SET);
VAR d: Ma.Def; i, k: INTEGER;
BEGIN
  i := N.Make(name);
  IF Ma.Finds(i, TRUE, FALSE, how, d) THEN
    k := 0;
    WHILE s[k] # 0X DO Ma.Put(d, Ch(s, k)); INC(k) END;
    Ma.Put(d, 0);
    Ma.Done(d, i, TRUE)
  END
END Ds;

(* \*name, in a .tm line: the text to its 0, less the joints *)
PROCEDURE Str(name: ARRAY OF CHAR);
VAR p: Ma.Macro; i, k: INTEGER; c: C.Tchar;
BEGIN
  i := N.Make(name); p := Ma.FindMn(i);
  IF p = NIL THEN Ma.NoSuch(i)
  ELSIF p.body # NIL THEN
    k := 0;
    WHILE p.body.c[k] # 0 DO
      c := p.body.c[k];
      IF c # C.Imp THEN Out.Char(CHR(C.Cbits(c))) END;
      INC(k)
    END
  END
END Str;

PROCEDURE Rn(a, b: ARRAY OF CHAR);
BEGIN
  Ma.Rename(N.Make(a), N.Make(b))
END Rn;

PROCEDURE Rm(name: ARRAY OF CHAR);
BEGIN
  Ma.Remove(N.Make(name))
END Rm;

PROCEDURE Als(a, b: ARRAY OF CHAR);
BEGIN
  Ma.Alias(N.Make(a), N.Make(b))
END Als;

PROCEDURE Watch(name: ARRAY OF CHAR);
BEGIN
  Ma.Watch(N.Make(name), TRUE)
END Watch;

PROCEDURE Nop;
END Nop;

(* troff's start: the requests, then .ds .T twice *)
PROCEDURE Start;
VAR k: INTEGER; name: ARRAY 8 OF CHAR;
BEGIN
  FOR k := 0 TO Requests - 1 DO
    name := "#000";
    name[1] := CHR(ORD("0") + k DIV 100);
    name[2] := CHR(ORD("0") + k DIV 10 MOD 10);
    name[3] := CHR(ORD("0") + k MOD 10);
    Ma.AddRequest(name, Nop)
  END;
  N.lastrq := N.Make("ds");
  Ds(".T", "ps", {}); Ds(".T", "ps", {})
END Start;

(* the reference's document *)
PROCEDURE Reference;
VAR d: Ma.Def; p: Ma.Macro; i: INTEGER;
BEGIN
  M.warn := 0;
  Rq(2, "watchlength"); Ma.SetWatchLength(40);
  Rq(3, "de"); De("xx", "hello	world|", {});
  Rq(6, "watch"); Watch("xx"); Watch("s");
  Rq(7, "de");
  De("xx", "second	line of text that is rather long indeed|", {});
  Rq(10, "ds"); Ds("s", "ab", {});
  Rq(11, "as"); Ds("s", "cd", {Ma.Append});
  Rq(12, "tm"); Out.String("s=["); Str("s"); Out.Char("]"); Out.Ln;
  Rq(13, "am"); De("xx", "more|", {Ma.Append});
  Rq(16, "watchlength"); Ma.SetWatchLength(5);
  Rq(17, "de"); De("xx", "short|", {});
  Rq(20, "watchlength"); Ma.SetWatchLength(30);
  Rq(21, "als"); Als("y", "xx");
  Rq(22, "als"); Als("z", "s");
  Rq(23, "watch"); Watch("z");
  Rq(24, "ds"); Ds("z", "new", {});
  Rq(25, "tm"); Out.String("s=["); Str("s"); Out.String("] z=[");
  Str("z"); Out.Char("]"); Out.Ln;
  Rq(26, "pm"); Ma.Pm(FALSE);
  Rq(27, "rn"); Rn("y", "w");
  Rq(28, "rm"); Rm("z");
  Rq(29, "pm"); Ma.Pm(FALSE);
  Rq(30, "rm"); Rm("s");
  Rq(31, "pm"); Ma.Pm(FALSE);
  Rq(32, "rn"); Rn("nothere", "q");
  Rq(33, "als"); Als("a", "nothere");
  M.warn := M.WarnMac;
  Rq(35, "rn"); Rn("nothere", "q");
  Rq(36, "als"); Als("a", "nothere");
  Rq(37, "rm"); Rm("w");
  Rq(38, "pm"); Ma.Pm(FALSE);
  Rq(39, "de");
  De("long", "0123456789012345678901234567890123456789012345678901234567890|0123456789012345678901234567890123456789012345678901234567890|", {});
  Rq(43, "de");
  De("long2", "0123456789012345678901234567890123456789012345678901234567890|012345678901234567890123456789012345678901234567890123456789|", {});
  Rq(47, "ds");
  Ds("st", "01234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567", {});
  Rq(48, "ds");
  Ds("st2", "0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456", {});
  Rq(49, "pm"); Ma.Pm(FALSE);
  Rq(50, "rm"); Rm("long"); Rm("long2"); Rm("st"); Rm("st2");
  Rq(51, "de");
  De("M", ".lds l loc|.tm l=[\*l]|.de l END|x|.END|.als k l|.watch k|.as l more|.tm k=[\*k]|.pm|.rm M|.tm still|", {});
  (* .M *)
  p := Ma.FindMn(N.Make("M")); INCL(p.flags, 2);  (* FLAG_USED *)
  inM := TRUE;
  Rq(65, "lds"); Ds("l", "loc", {Ma.Local});
  Rq(65, "tm"); Out.String("l=["); Str("l"); Out.Char("]"); Out.Ln;
  Rq(65, "de"); De("l", "x|", {});
  page := TRUE;  (* the x *)
  Ma.NoSuch(N.Make("END"));
  Rq(65, "als"); Als("k", "l");
  Rq(65, "watch"); Watch("k");
  Rq(65, "as"); Ds("l", "more", {Ma.Append});
  Rq(65, "tm"); Out.String("k=["); Str("k"); Out.Char("]"); Out.Ln;
  Rq(65, "pm"); Ma.Pm(FALSE);
  Rq(65, "rm"); Rm("M");
  Rq(65, "tm"); Out.String("still"); Out.Ln;
  EXCL(p.flags, 2); inM := FALSE; macro := NIL;
  Rq(66, "tm"); Out.String("l=["); Str("l"); Out.String("] k=[");
  Str("k"); Out.Char("]"); Out.Ln;
  Rq(67, "als"); Als("p", "p");
  Rq(68, "de"); De("p", "in p|", {});
  Rq(71, "als"); Als("p", "p");
  Rq(72, "pm"); Ma.Pm(FALSE);
  Rq(73, "watch"); Watch("new1");
  Rq(74, "de"); De("new1", "n|", {});
  Rq(77, "watch"); Watch("u");
  (* .ds u aéb: copy mode reads the é as its code, with COPYBIT *)
  Rq(78, "ds"); i := N.Make("u");
  IF Ma.Finds(i, TRUE, FALSE, {}, d) THEN
    Ma.Put(d, ORD("a")); Ma.Put(d, C.With(0E9H, C.CopyBit));
    Ma.Put(d, ORD("b")); Ma.Put(d, 0); Ma.Done(d, i, TRUE)
  END
END Reference;

(* The tchars of name's text, and those with TAILBIT *)
PROCEDURE Count(name: ARRAY OF CHAR);
VAR p: Ma.Macro; k, n: INTEGER;
BEGIN
  p := Ma.FindMn(N.Make(name)); k := 0; n := 0;
  WHILE p.body.c[k] # 0 DO
    IF C.IsTail(p.body.c[k]) THEN INC(n) END;
    INC(k)
  END;
  Out.String(name); Out.Char(" "); Out.Int(k, 0); Out.Char(" ");
  Out.Int(n, 0); Out.Ln
END Count;

(* what the reference gets wrong *)
PROCEDURE Fixed;
VAR d: Ma.Def; i: INTEGER;
BEGIN
  M.warn := 0; line := 0; page := FALSE;
  Out.String("--"); Out.Ln;
  RoffDiag.Start; RoffDiag.String("--"); RoffDiag.Ln; RoffDiag.End;
  (* .rn x x leaves x as it is; the reference's x is left empty *)
  Ds("x", "keep", {}); Rn("x", "x");
  Out.String("x=["); Str("x"); Out.Char("]"); Out.Ln;
  Rm("x");
  (* .als p p, twice, left p and what it names with two links where
     there is one alias: the reference's .rm p then keeps p's text for
     ever, and .pm counts it; here both go *)
  Ma.Pm(TRUE); Rm("p"); Ma.Pm(TRUE);
  (* an alias made anew lets go of what it named: v's text goes when v
     is removed *)
  Ds("v", "1", {}); Ds("v2", "2", {});
  Ma.Pm(TRUE);
  Als("a2", "v"); Als("a2", "v2"); Rm("v");
  Ma.Pm(TRUE);
  Rm("a2"); Rm("v2");
  Ma.Pm(TRUE);
  (* #1a: text appended is spliced on, with no joint; the reference's
     has an IMP between ab and cd, and between the two lines *)
  Rq(0, "ds"); Ds("j", "ab", {}); Rq(0, "as"); Ds("j", "cd", {Ma.Append});
  Out.String("j=["); Str("j"); Out.Char("]"); Out.Ln; Count("j");
  Rq(0, "de"); De("mj", "a|", {}); Rq(0, "am"); De("mj", "b|", {Ma.Append});
  Count("mj");
  (* #4a: \(ul and \- in a watch message; the reference's give ? *)
  Ma.under := 300; Ma.minus := 301;
  Rq(0, "watch"); Watch("w4");
  Rq(0, "ds"); i := N.Make("w4");
  IF Ma.Finds(i, TRUE, FALSE, {}, d) THEN
    Ma.Put(d, ORD("a")); Ma.Put(d, 300); Ma.Put(d, 301); Ma.Put(d, 0);
    Ma.Done(d, i, TRUE)
  END;
  (* #5a: .als's watch message; the reference's is
     "als: creating alias  to stringa5 t5" *)
  Rq(0, "watch"); Watch("a5");
  Rq(0, "ds"); Ds("t5", "x", {});
  Rq(0, "als"); Als("a5", "t5")
END Fixed;

BEGIN
  RoffDiag.SetName("troff");
  page := FALSE; inM := FALSE; macro := NIL; line := 0;
  M.where := Where; M.stack := Stack; Ma.local := Local;
  Start;
  Reference;
  Fixed
END TroffMacrosTest.
