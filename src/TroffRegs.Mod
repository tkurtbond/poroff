MODULE TroffRegs;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n4.c	1.8	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n4.c	1.102 (gritter) 10/23/09
 *)
(*
 * Copyright 2002 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "ni.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)ni.c	1.47 (gritter) 12/17/06
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffRegs: troff's number registers. From heirloom-doctools'
   troff/n4.c, the table (_grownumtab, nrehash, nunhash, findr, findr1,
   _findr, usedr, clrnr, regcnt) and the formats (fnumb, decml, roman,
   roman0, abc, abc0, wrc), and ni.c's initnumtab; CDDL, as they are.

   A table is an array of registers, in slots, grown by 20 when no
   slot is free, with 128 hash chains (NHASH) through the slots in use.
   A slot is free when its name, r, is 0; a register removed while
   aliases still point at it keeps its slot with r = -1, out of the
   chains. The global table, numtab, starts with the fifteen registers
   of initnumtab in its first slots, which troff reaches by place (PN,
   NL, ...). A macro being read may have a table of its own, for its
   local registers: the input layer (Phase 7.3) gives it through the
   hook frame, NIL when no macro is being read.

   In the C a register is a struct in the table's array, and a pointer
   to it dangles when the array grows. Here each slot holds a record
   that stays where it is, so a register found stays good. In the C an
   alias names its register by its slot in the table the alias is
   found in, which is wrong when one is local and the other global
   (PLAN.md, Phase 7.1, #2a); here an alias holds the register, to. *)

IMPORT SYSTEM, RoffDiag, RoffReals, RoffStrings, TroffChars, TroffMsg,
  TroffNames;

CONST
  (* the registers of initnumtab, by place *)
  PN* = 0;  NL* = 1;  YR* = 2;  HP* = 3;  CT* = 4;  DN* = 5;  MO* = 6;
  DY* = 7;  DW* = 8;  LN* = 9;  DL* = 10;  ST* = 11;  SB* = 12;
  CD* = 13;  PID* = 14;
  NNames = 15;  (* how many *)
  GrowBy = 20;  (* the slots a table grows by *)
  RomanLimit = 40000;  (* the first number roman numerals can't put *)

  (* flags, as tdef.h's enum flags *)
  FlagWatch* = 0;  FlagString* = 1;  FlagUsed* = 2;  FlagDiversion* = 3;
  FlagLocal* = 4;  FlagParagraph* = 5;

  (* what a built-in register gives (Value.kind) *)
  None* = 0;  (* nothing now: troff takes the name as the user's *)
  Int* = 1;  (* an integer, i *)
  Real* = 2;  (* a number, r, put as an integer if it is one *)
  Text* = 3;  (* characters, text *)

  NumBuf = 16;  (* the characters a number is put in: wrc's numbuf *)

TYPE
  Tchar = TroffChars.Tchar;
  Table* = POINTER TO TableDesc;
  Reg* = POINTER TO RegDesc;
  RegDesc* = RECORD
    r*: INTEGER;  (* the name, as TroffNames gives it; 0 when free *)
    fmt*: INTEGER;  (* the format: 0, a width, "a", "A", "i", "I";
      -1 for a floating-point register *)
    inc*, val*: INTEGER;  (* the increment and the value *)
    aln*: INTEGER;  (* if > 0, an alias of the register to, whose slot
      is aln-1; if < 0, an alias of the built-in register -aln *)
    to-: Reg;  (* what an alias of a register names *)
    nlink*: INTEGER;  (* the aliases of it, and it *)
    fval*, finc*: REAL;  (* a floating-point register's value and
      increment *)
    flags*: SET;
    link: Reg;  (* the next in its hash chain *)
    slot-: INTEGER;  (* its place in its table *)
    table-: Table  (* its table *)
  END;
  Slots = POINTER TO ARRAY OF Reg;
  TableDesc* = RECORD
    n-: INTEGER;  (* the slots: NN *)
    regs: Slots;
    hash: ARRAY 128 OF Reg
  END;

  (* puts out the character c of a number (wrc, pchar): 1 if it was
     put, 0 if not *)
  Writer* = PROCEDURE (c: Tchar): INTEGER;

  (* characters to read next, as _setn pushes them back: c[0..n-1] *)
  Tchars* = POINTER TO ARRAY OF Tchar;
  Chars* = RECORD
    n*: INTEGER;
    c*: Tchars
  END;

  (* what a built-in register gives now *)
  Value* = RECORD
    kind*: INTEGER;  (* None, Int, Real or Text *)
    i*: INTEGER;
    r*: REAL;  (* a float, as the C's fl *)
    text*: Chars
  END;

  (* sets v to what a built-in register gives now; v.kind is Int and
     v.i 0, and v.text empty, when it is called *)
  Builtin* = PROCEDURE (VAR v: Value);

  (* a built-in register, in _setn's order *)
  BuiltinDesc = RECORD
    name: ARRAY 20 OF CHAR;  (* its name, the dot left out *)
    two: INTEGER;  (* for a name of 2: its second character's code *)
    get: Builtin  (* NIL until its module enters it *)
  END;

VAR
  numtab-: Table;  (* the global registers *)
  frame*: PROCEDURE (): Table;  (* the table of the macro being read,
    or NIL if no macro is *)
  regcnt: INTEGER;  (* registers in use, in all tables, for .R *)
  nform: INTEGER;  (* the format, as decml counts its width down *)
  nrbits: Tchar;  (* the font and size bits of a number's characters *)
  builtins: ARRAY 160 OF BuiltinDesc;  (* _setn's, in its order *)
  nbuiltins: INTEGER;
  firstlong: INTEGER;  (* the first of builtins with a long name *)
  numbuf: Chars;  (* where Put puts a number's characters *)

(* NHASH *)
PROCEDURE Hash(i: INTEGER): INTEGER;
BEGIN
  RETURN SYSTEM.VAL(INTEGER, (SYSTEM.VAL(SET, ASH(i, -6))
    / SYSTEM.VAL(SET, i)) * {0..6})
END Hash;

(* An empty table, for a macro's local registers *)
PROCEDURE NewTable*(): Table;
VAR t: Table; i: INTEGER;
BEGIN
  NEW(t); t.n := 0; t.regs := NIL;
  FOR i := 0 TO 127 DO t.hash[i] := NIL END;
  RETURN t
END NewTable;

(* The register in slot i of numtab *)
PROCEDURE Get*(i: INTEGER): Reg;
BEGIN
  RETURN numtab.regs[i]
END Get;

(* Clears p's fields, as clrnr's memset, but its place *)
PROCEDURE Zero(p: Reg);
BEGIN
  p.r := 0; p.fmt := 0; p.inc := 0; p.val := 0; p.aln := 0;
  p.nlink := 0; p.fval := 0; p.finc := 0; p.flags := {}; p.link := NIL;
  p.to := NIL
END Zero;

(* Makes the hash chains of t's slots anew (nrehash) *)
PROCEDURE Rehash(t: Table);
VAR i, h: INTEGER; p: Reg;
BEGIN
  FOR i := 0 TO 127 DO t.hash[i] := NIL END;
  FOR i := 0 TO t.n - 1 DO t.regs[i].link := NIL END;
  FOR i := 0 TO t.n - 1 DO
    p := t.regs[i];
    IF p.r # 0 THEN
      h := Hash(p.r); p.link := t.hash[h]; t.hash[h] := p
    END
  END
END Rehash;

(* Adds GrowBy free slots to t (_grownumtab); numtab's first growth puts
   in initnumtab's registers, and every table's first makes its chains.
   Later growths leave the chains as they are, as the C's moving them
   with the array does. *)
PROCEDURE Grow(t: Table);
VAR new: Slots; i: INTEGER; p: Reg;
BEGIN
  NEW(new, t.n + GrowBy);
  FOR i := 0 TO t.n - 1 DO new[i] := t.regs[i] END;
  FOR i := t.n TO t.n + GrowBy - 1 DO
    NEW(p); Zero(p); p.slot := i; p.table := t; new[i] := p
  END;
  t.regs := new;
  IF t.n = 0 THEN
    IF t = numtab THEN
      new[PN].r := ORD("%");
      new[NL].r := TroffChars.Pair(ORD("n"), ORD("l"));
      new[YR].r := TroffChars.Pair(ORD("y"), ORD("r"));
      new[HP].r := TroffChars.Pair(ORD("h"), ORD("p"));
      new[CT].r := TroffChars.Pair(ORD("c"), ORD("t"));
      new[DN].r := TroffChars.Pair(ORD("d"), ORD("n"));
      new[MO].r := TroffChars.Pair(ORD("m"), ORD("o"));
      new[DY].r := TroffChars.Pair(ORD("d"), ORD("y"));
      new[DW].r := TroffChars.Pair(ORD("d"), ORD("w"));
      new[LN].r := TroffChars.Pair(ORD("l"), ORD("n"));
      new[DL].r := TroffChars.Pair(ORD("d"), ORD("l"));
      new[ST].r := TroffChars.Pair(ORD("s"), ORD("t"));
      new[SB].r := TroffChars.Pair(ORD("s"), ORD("b"));
      new[CD].r := TroffChars.Pair(ORD("c"), ORD("."));
      new[PID].r := TroffChars.Pair(ORD("$"), ORD("$"))
    END;
    t.n := t.n + GrowBy;
    Rehash(t)
  ELSE
    t.n := t.n + GrowBy
  END
END Grow;

(* Takes p out of its hash chain (nunhash), if its table is numtab or
   that of the macro being read *)
PROCEDURE Unhash*(p: Reg);
VAR q, prev: Reg; h: INTEGER;
BEGIN
  IF (p.r # 0) & ((p.table = numtab) OR (frame # NIL) & (p.table = frame())) THEN
    h := Hash(p.r); q := p.table.hash[h]; prev := NIL;
    WHILE (q # NIL) & (q # p) DO prev := q; q := q.link END;
    IF q # NIL THEN
      IF prev = NIL THEN p.table.hash[h] := p.link ELSE prev.link := p.link END;
      p.link := NIL
    END
  END
END Unhash;

(* The register i in t, or NIL (findr1). rd: warn if it is made; aln:
   0 finds aliases themselves, 1 what they name, 2 also gives in ro the
   aln of an alias of a built-in and NIL; create: make it if not
   there. *)
PROCEDURE Find1(t: Table; i: INTEGER; rd: BOOLEAN; aln: INTEGER;
  create: BOOLEAN; VAR ro: INTEGER): Reg;
VAR p: Reg; h, k: INTEGER; s: TroffNames.String;
BEGIN
  ro := 0;
  IF (i = 0) OR (i = -2) THEN RETURN NIL END;
  h := Hash(i);
  p := t.hash[h];
  WHILE p # NIL DO
    IF p.r = i THEN
      IF (p.aln < 0) & (aln > 1) THEN ro := p.aln; RETURN NIL
      ELSIF (p.aln >= 0) OR (aln = 0) THEN
        IF (aln # 0) & (p.aln > 0) THEN RETURN p.to END;
        RETURN p
      END
    END;
    p := p.link
  END;
  IF create THEN
    IF rd & TroffMsg.Warns(TroffMsg.WarnReg) THEN
      s := TroffNames.Name(i);
      TroffMsg.Begin; RoffDiag.String("no such register ");
      RoffDiag.String(s^); TroffMsg.End
    END;
    (* the C's "too many number registers" comes only when realloc
       fails; here NEW halts *)
    k := 0;
    LOOP
      IF k = t.n THEN Grow(t) END;
      p := t.regs[k];
      IF p.r = 0 THEN
        p.r := i; p.link := t.hash[h]; t.hash[h] := p;
        INC(regcnt);
        IF t # numtab THEN INCL(p.flags, FlagLocal) END;
        RETURN p
      END;
      INC(k)
    END
  END;
  RETURN NIL
END Find1;

(* The register i (_findr): first among the local registers of the
   macro being read, made there if force = 1, then among the global
   ones, made there if force >= 0 *)
PROCEDURE Find*(i: INTEGER; rd: BOOLEAN; aln, force: INTEGER;
  VAR ro: INTEGER): Reg;
VAR t: Table; p: Reg;
BEGIN
  IF frame # NIL THEN
    t := frame();
    IF t # NIL THEN
      p := Find1(t, i, rd, aln, force = 1, ro);
      IF p # NIL THEN RETURN p END
    END
  END;
  RETURN Find1(numtab, i, rd, aln, force >= 0, ro)
END Find;

(* The register i, made if it isn't there (findr) *)
PROCEDURE FindR*(i: INTEGER): Reg;
VAR ro: INTEGER;
BEGIN
  RETURN Find(i, FALSE, 1, 0, ro)
END FindR;

(* The register i, or NIL if it has never been used (usedr) *)
PROCEDURE UsedR*(i: INTEGER): Reg;
VAR ro: INTEGER;
BEGIN
  RETURN Find(i, FALSE, 1, -1, ro)
END UsedR;

(* Frees p's slot (clrnr). Like the C, it clears p's link too, so a
   register still in a chain cuts it there. *)
PROCEDURE Clear*(p: Reg);
BEGIN
  IF p # NIL THEN Zero(p); DEC(regcnt) END
END Clear;

(* Puts p in its table's hash chain *)
PROCEDURE Chain(p: Reg);
VAR h: INTEGER;
BEGIN
  h := Hash(p.r); p.link := p.table.hash[h]; p.table.hash[h] := p
END Chain;

(* If p is an alias of a register, takes one from that register's
   links, freeing it if it was removed and this was its last alias.
   The C's caserr looks for the register by p's name after taking p
   out of its chain, so finds none, or a global of the same name
   (PLAN.md, Phase 7.1, #3a): a removed register then keeps its slot
   for ever. *)
PROCEDURE Unlink(p: Reg);
VAR q: Reg;
BEGIN
  IF p.aln > 0 THEN
    q := p.to; DEC(q.nlink);
    IF (q.nlink <= 0) & (q # p) THEN Unhash(q); Clear(q) END
  END;
  p.aln := 0; p.to := NIL
END Unlink;

(* Makes p an alias of q, as casealn does once it has found them *)
PROCEDURE Link*(p, q: Reg);
BEGIN
  p.aln := q.slot + 1; p.to := q;
  IF q.nlink = 0 THEN q.nlink := 1 END;
  INC(q.nlink)
END Link;

(* The value of .R: numtab's free slots, less the local registers *)
PROCEDURE Free*(): INTEGER;
BEGIN
  RETURN numtab.n - regcnt
END Free;

(* c OR the bits of a number's characters *)
PROCEDURE Or(c: INTEGER; bits: Tchar): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, LONG(c))
    + SYSTEM.VAL(SYSTEM.SET64, bits))
END Or;

(* decml: i, not negative, in decimal, at least nform digits. i is a
   LONGINT so that the most negative INTEGER's magnitude fits (#2b) *)
PROCEDURE Decimal(i: LONGINT; w: Writer): INTEGER;
VAR j: LONGINT; k: INTEGER;
BEGIN
  k := 0; DEC(nform);
  j := i DIV 10;
  IF (j # 0) OR (nform > 0) THEN k := Decimal(j, w) END;
  RETURN k + w(Or(SHORT(i MOD 10) + ORD("0"), nrbits))
END Decimal;

(* the letter for digit place d of ones ("ixcmz") or fives ("vldw"):
   below RomanLimit every place has its letters *)
PROCEDURE Letter(s-: ARRAY OF CHAR; d: INTEGER): INTEGER;
BEGIN
  IF d < LEN(s) THEN RETURN ORD(s[d]) ELSE RETURN 0 END
END Letter;

(* roman0: i, from digit place d up, ones and fives the letters *)
PROCEDURE Roman0(i, d: INTEGER; ones-, fives-: ARRAY OF CHAR;
  w: Writer): INTEGER;
VAR q, rem, k, c: INTEGER;
BEGIN
  IF i = 0 THEN RETURN 0 END;
  k := Roman0(i DIV 10, d + 1, ones, fives, w);
  i := i MOD 10; q := i DIV 5; rem := i MOD 5;
  IF rem = 4 THEN
    INC(k, w(Or(Letter(ones, d), nrbits)));
    IF q # 0 THEN c := Letter(ones, d + 1) ELSE c := Letter(fives, d) END;
    RETURN k + w(Or(c, nrbits))
  END;
  IF q # 0 THEN INC(k, w(Or(Letter(fives, d), nrbits))) END;
  WHILE rem > 0 DO INC(k, w(Or(Letter(ones, d), nrbits))); DEC(rem) END;
  RETURN k
END Roman0;

(* abc0 *)
PROCEDURE Alpha0(i: LONGINT; w: Writer): INTEGER;
VAR j: LONGINT; k: INTEGER;
BEGIN
  k := 0; j := i DIV 26;
  IF j # 0 THEN k := Alpha0(j - 1, w) END;
  RETURN k + w(Or(SHORT(i MOD 26) + nform, nrbits))
END Alpha0;

(* Puts out i in the format form (fnumb), each character with bits,
   through w, and gives the sum of w's results: 0, or a width of at
   least that many digits, in decimal; "i" or "I" in roman numerals,
   "a" or "A" in letters (a to z, then aa); anything else in decimal.

   Two differences from the C, the user's choices of 2026-12-07
   (docs/user/differences.md): roman numerals stop at 39999, where
   the C's letters run out (it cut the numeral there, and read past
   "vldw" from 100000), and a number beyond is put in decimal with
   groff's error (#1c); and the most negative INTEGER is put as it is,
   where the C's -i overflowed into garbage (#2b). *)
PROCEDURE Format*(i, form: INTEGER; bits: Tchar; w: Writer): INTEGER;
VAR j: INTEGER; m: LONGINT;
BEGIN
  IF ((form = ORD("i")) OR (form = ORD("I")))
      & ((i >= RomanLimit) OR (i <= -RomanLimit)) THEN
    TroffMsg.Begin; RoffDiag.String("register value "); RoffDiag.Int(i);
    RoffDiag.String(" is beyond range representable in '");
    RoffDiag.Char(CHR(form)); RoffDiag.String("' format"); TroffMsg.End;
    form := 0
  END;
  nform := form; nrbits := bits;
  j := 0; m := i;
  IF m < 0 THEN j := w(Or(ORD("-"), bits)); m := -m END;
  IF (form = ORD("i")) OR (form = ORD("I")) THEN
    IF m = 0 THEN RETURN j + w(Or(ORD("0"), bits))
    ELSIF form = ORD("i") THEN
      RETURN j + Roman0(SHORT(m), 0, "ixcmz", "vldw", w)
    ELSE RETURN j + Roman0(SHORT(m), 0, "IXCMZ", "VLDW", w)
    END
  ELSIF (form = ORD("a")) OR (form = ORD("A")) THEN
    IF m = 0 THEN RETURN j + w(Or(ORD("0"), bits))
    ELSE RETURN j + Alpha0(m - 1, w)
    END
  ELSE
    RETURN j + Decimal(m, w)
  END
END Format;

(* x toward 0, as C's (int) does; MIN(INTEGER) out of range, where the
   C's is undefined *)
PROCEDURE Trunc*(x: REAL): INTEGER;
BEGIN
  IF ~((x >= -2147483648.0) & (x < 2147483648.0)) THEN RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* Chars *)

(* Empties t *)
PROCEDURE Clean*(VAR t: Chars);
BEGIN
  t.n := 0
END Clean;

(* Adds c to t *)
PROCEDURE Put*(VAR t: Chars; c: Tchar);
VAR a: Tchars; i: INTEGER;
BEGIN
  IF t.c = NIL THEN NEW(t.c, 32)
  ELSIF t.n = LEN(t.c^) THEN
    NEW(a, 2 * LEN(t.c^));
    FOR i := 0 TO t.n - 1 DO a[i] := t.c[i] END;
    t.c := a
  END;
  t.c[t.n] := c; INC(t.n)
END Put;

(* Adds s's bytes to t, as cpushback does, each a character of its own.
   The C's char is signed on most hosts, so a byte from 128 up becomes a
   negative tchar there; here it is the byte, 128 to 255 *)
PROCEDURE PutString*(VAR t: Chars; s-: ARRAY OF CHAR);
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Put(t, ORD(s[i])); INC(i) END
END PutString;

(* wrc: puts c into numbuf, up to NumBuf characters *)
PROCEDURE Wrc(c: Tchar): INTEGER;
BEGIN
  IF numbuf.n >= NumBuf THEN RETURN 0 END;
  Put(numbuf, c);
  RETURN 1
END Wrc;

(* setn1: puts i in the format form, each character with bits, into
   t, up to the 16 characters of wrc's numbuf *)
PROCEDURE PutNumber*(VAR t: Chars; i, form: INTEGER; bits: Tchar);
VAR k, n: INTEGER;
BEGIN
  numbuf.n := 0;
  n := Format(i, form, bits, Wrc);
  FOR k := 0 TO numbuf.n - 1 DO Put(t, numbuf.c[k]) END
END PutNumber;

(* "%g" of x, into t *)
PROCEDURE PutReal(VAR t: Chars; x: REAL);
VAR b: ARRAY 40 OF CHAR;
BEGIN
  RoffReals.G(x, b); PutString(t, b)
END PutReal;

(* Messages *)

(* errprint's "%s: ", the request being done, beginning a message *)
PROCEDURE BeginRq;
VAR n: RoffStrings.String;
BEGIN
  TroffMsg.Begin;
  n := TroffNames.Name(TroffNames.lastrq);
  RoffDiag.String(n^); RoffDiag.String(": ")
END BeginRq;

PROCEDURE Local(p: Reg);
BEGIN
  IF FlagLocal IN p.flags THEN RoffDiag.String("local ") END
END Local;

PROCEDURE PutName(i: INTEGER);
VAR n: RoffStrings.String;
BEGIN
  n := TroffNames.Name(i); RoffDiag.String(n^)
END PutName;

(* prwatchn: tells of p's value, if it is watched *)
PROCEDURE Watched*(p: Reg);
VAR b: ARRAY 40 OF CHAR;
BEGIN
  IF (p # NIL) & (FlagWatch IN p.flags) THEN
    BeginRq; Local(p);
    IF p.fmt = -1 THEN
      RoffDiag.String("floating-point register "); PutName(p.r);
      RoffDiag.String(" set to "); RoffReals.G(p.fval, b);
      RoffDiag.String(b); RoffDiag.String(", increment ");
      RoffReals.G(p.finc, b); RoffDiag.String(b)
    ELSE
      RoffDiag.String("register "); PutName(p.r);
      RoffDiag.String(" set to "); RoffDiag.Int(p.val);
      RoffDiag.String(", increment "); RoffDiag.Int(p.inc)
    END;
    TroffMsg.End
  END
END Watched;

(* Setting *)

(* setnr: sets the register name, made if need be, to val and inc *)
PROCEDURE SetNr*(name: ARRAY OF CHAR; val, inc: INTEGER);
VAR p: Reg;
BEGIN
  p := FindR(TroffNames.Make(name));
  IF p # NIL THEN
    p.val := val; p.inc := inc;
    IF p.fmt = -1 THEN p.fmt := 0 END;
    Watched(p)
  END
END SetNr;

(* setnrf: sets the register name, made if need be, to the
   floating-point val and inc *)
PROCEDURE SetNrF*(name: ARRAY OF CHAR; val, inc: REAL);
VAR p: Reg;
BEGIN
  p := FindR(TroffNames.Make(name));
  IF p # NIL THEN
    p.fval := val; p.val := Trunc(val);
    p.finc := inc; p.inc := Trunc(inc);
    p.fmt := -1;
    Watched(p)
  END
END SetNrF;

(* What .nr, .nrf, .lnr, .lnrf and \R do once each number is read
   (casnr1, setr); the caller tells of it by Watched when done. *)

(* casnr1's register: rq, made if need be, local if local *)
PROCEDURE NrReg*(rq: INTEGER; local: BOOLEAN): Reg;
VAR ro: INTEGER;
BEGIN
  IF local THEN RETURN Find(rq, FALSE, 1, 1, ro)
  ELSE RETURN Find(rq, FALSE, 1, 0, ro)
  END
END NrReg;

(* sets p's value to n, or, if flt, to the floating-point f too *)
PROCEDURE SetValue*(p: Reg; n: INTEGER; f: REAL; flt: BOOLEAN);
BEGIN
  p.val := n;
  IF flt THEN p.fval := f; p.fmt := -1
  ELSIF p.fmt = -1 THEN p.fmt := 0
  END
END SetValue;

(* sets p's increment to n, and, if flt, to the floating-point f *)
PROCEDURE SetInc*(p: Reg; n: INTEGER; f: REAL; flt: BOOLEAN);
BEGIN
  p.inc := n;
  IF flt THEN p.finc := f END
END SetInc;

(* caseaf, once its argument is read: sets i's format to k, which is
   the number of digits, or the character, given. *)
PROCEDURE SetFormat*(i, k: INTEGER);
VAR p: Reg; n: INTEGER;
BEGIN
  p := FindR(i);
  IF p.fmt = -1 THEN
    IF TroffMsg.Warns(TroffMsg.WarnRange) THEN
      TroffMsg.Error("cannot change format of floating-point register")
    END
  ELSE
    p.fmt := k MOD 256;
    IF FlagWatch IN p.flags THEN
      BeginRq; RoffDiag.String("format of "); Local(p);
      RoffDiag.String("register "); PutName(i); RoffDiag.String(" set to ");
      IF p.fmt > ORD(" ") THEN RoffDiag.Char(CHR(p.fmt))
      ELSE
        (* the C writes k zeros into 40 bytes, past them for a k of
           256 to 288 (decision 11): the format's are written here *)
        FOR n := 1 TO p.fmt DO RoffDiag.Char("0") END
      END;
      TroffMsg.End
    END
  END
END SetFormat;

(* setaf, for \g: the format of i, if it has been used, as characters
   to read: n of c (n is 0 if it hasn't) *)
PROCEDURE FormatOf*(i: INTEGER; VAR c: CHAR; VAR n: INTEGER);
VAR p: Reg;
BEGIN
  p := UsedR(i); n := 0; c := "0";
  IF p # NIL THEN
    IF p.fmt > 20 THEN c := CHR(p.fmt); n := 1
    ELSIF p.fmt = -1 THEN n := 1
    ELSIF p.fmt = 0 THEN n := 1
    ELSE n := p.fmt
    END
  END
END FormatOf;

(* casewatchn's, for one name: watches j, made if need be, or not *)
PROCEDURE SetWatch*(j: INTEGER; on: BOOLEAN);
VAR p: Reg;
BEGIN
  p := FindR(j);
  IF p # NIL THEN
    IF on THEN INCL(p.flags, FlagWatch) ELSE EXCL(p.flags, FlagWatch) END
  END
END SetWatch;

(* Built-in registers *)

(* Adds name, dot and all, to the built-ins, in _setn's order *)
PROCEDURE AddBuiltin(name: ARRAY OF CHAR);
BEGIN
  COPY(name, builtins[nbuiltins].name);
  IF (name[0] = ".") & (name[1] # 0X) & (name[2] = 0X) THEN
    builtins[nbuiltins].two := ORD(name[1])
  ELSE builtins[nbuiltins].two := -1
  END;
  builtins[nbuiltins].get := NIL;
  INC(nbuiltins)
END AddBuiltin;

(* Enters get as the built-in register name, one of _setn's (".s",
   ".warn", "lss", ...): a later module's, for its state *)
PROCEDURE Enter*(name: ARRAY OF CHAR; get: Builtin);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE (k < nbuiltins) & (builtins[k].name # name) DO INC(k) END;
  ASSERT(k < nbuiltins);
  builtins[k].get := get
END Enter;

(* the built-in register i is, or -1: _setn's switch on the second
   character of a name of two whose first, taken in 7 bits as the C
   takes it, is "."; then its comparisons of a long name with those it
   knows *)
PROCEDURE Which(i: INTEGER): INTEGER;
VAR k: INTEGER; name: RoffStrings.String;
BEGIN
  IF i < TroffNames.MaxRq2 THEN
    IF (i > 0) & (i MOD 128 = ORD(".")) THEN
      k := 0;
      WHILE (k < firstlong) & (builtins[k].two # i DIV 256) DO INC(k) END;
      IF k < firstlong THEN RETURN k END
    END
  ELSE
    name := TroffNames.Name(i);
    k := firstlong;
    WHILE (k < nbuiltins) & (builtins[k].name # name^) DO INC(k) END;
    IF k < nbuiltins THEN RETURN k END
  END;
  RETURN -1
END Which;

(* the value of the built-in k now *)
PROCEDURE GetBuiltin(k: INTEGER; VAR v: Value);
BEGIN
  v.kind := Int; v.i := 0; v.r := 0; Clean(v.text);
  IF builtins[k].get # NIL THEN builtins[k].get(v) END
END GetBuiltin;

(* _setn(tm): TRUE if i is a built-in register now *)
PROCEDURE IsBuiltin*(i: INTEGER): BOOLEAN;
VAR k: INTEGER; v: Value;
BEGIN
  k := Which(i);
  IF k < 0 THEN RETURN FALSE END;
  GetBuiltin(k, v);
  RETURN v.kind # None
END IsBuiltin;

(* _setn, once the sign and the name are read: puts into t what \n
   gives of the register i, f its sign (1 for +, -1 for -, else 0):
   the built-in i, if it is one now; else the user's i, made if need
   be (warning of it), first incremented by f times its increment, or,
   if it is an alias of a built-in, that built-in. *)
PROCEDURE Interpolate*(i, f: INTEGER; VAR t: Chars);
VAR k, j, n, hops: INTEGER; p: Reg; v: Value;
BEGIN
  hops := 0;
  LOOP
    k := Which(i);
    IF k >= 0 THEN
      GetBuiltin(k, v);
      CASE v.kind OF
      | Int: PutNumber(t, v.i, 0, 0); RETURN
      | Real:
        n := Trunc(v.r);
        IF (v.r >= -2147483648.0) & (v.r < 2147483648.0) & (n = v.r) THEN
          PutNumber(t, n, 0, 0)
        ELSE PutReal(t, v.r)
        END;
        RETURN
      | Text: FOR n := 0 TO v.text.n - 1 DO Put(t, v.text.c[n]) END; RETURN
      | None:
      END
    END;
    p := Find(i, TRUE, 2, 0, j);
    IF p # NIL THEN
      IF p.fmt = -1 THEN
        p.fval := p.fval + p.finc * f;
        IF p.finc # 0 THEN Watched(p) END;
        PutReal(t, p.fval)
      ELSE
        p.val := p.val + p.inc * f;
        IF p.inc # 0 THEN Watched(p) END;
        PutNumber(t, p.val, p.fmt, 0)
      END;
      RETURN
    ELSIF (j < 0) & (hops < 2) THEN
      (* an alias of a built-in: that built-in. One that is None now
         is taken as the user's again, which in the C is the same
         alias, round and round for ever: here it gives 0 *)
      i := -j; INC(hops)
    ELSE
      PutNumber(t, 0, 0, 0); RETURN
    END
  END
END Interpolate;

(* Removing, renaming and aliasing *)

PROCEDURE NoSuch(i: INTEGER);
BEGIN
  IF TroffMsg.Warns(TroffMsg.WarnReg) THEN
    TroffMsg.Begin; RoffDiag.String("no such register "); PutName(i);
    TroffMsg.End
  END
END NoSuch;

(* Takes a link from p, which a name no longer names: frees it if
   nothing else names it, else keeps it, out of the chains, for its
   aliases *)
PROCEDURE Drop(p: Reg);
BEGIN
  Unhash(p);
  IF p.nlink > 0 THEN DEC(p.nlink) END;
  IF p.nlink = 0 THEN Clear(p) ELSE p.r := -1 END
END Drop;

(* caserr, for one name: removes the register i, local or global, as
   found first; if it is an alias, what it names loses a link *)
PROCEDURE Remove*(i: INTEGER);
VAR p: Reg; ro: INTEGER;
BEGIN
  p := Find(i, FALSE, 0, -1, ro);
  IF p # NIL THEN
    Unhash(p); Unlink(p);
    IF FlagWatch IN p.flags THEN
      BeginRq; RoffDiag.String("removing "); Local(p);
      RoffDiag.String("register "); PutName(i); TroffMsg.End
    END;
    Drop(p)
  END
END Remove;

(* casernn: renames the register i, local or global as found first, to
   j, which loses what it had (its aliases keep it). The C copies i
   over j, its hash link too, and frees i without taking it out of its
   chain, which crosses the chain when i and j share one: troff then
   looks for ever (#1a). Here i's register itself takes the name, so
   its aliases go on naming it, as in groff, where the C's name a
   freed slot; it is copied only into a local j that a global i finds
   in a macro, whose table isn't i's. *)
PROCEDURE Rename*(i, j: INTEGER);
VAR kp, np: Reg; ro, force: INTEGER;
BEGIN
  kp := Find(i, FALSE, 0, -1, ro);
  IF kp = NIL THEN NoSuch(i); RETURN
  ELSIF i = j THEN RETURN  (* the C removes i; groff does nothing *)
  END;
  IF FlagLocal IN kp.flags THEN force := 1 ELSE force := 0 END;
  np := Find(j, FALSE, 0, force, ro);
  IF np.nlink # 0 THEN
    Drop(np); np := Find(j, FALSE, 0, force, ro)
  END;
  (* j as an alias lets go of what it named, which the C keeps *)
  Unlink(np);
  IF np.table = kp.table THEN
    Unhash(np); Clear(np);
    Unhash(kp); kp.r := j; Chain(kp)
  ELSE
    np.fmt := kp.fmt; np.inc := kp.inc; np.val := kp.val;
    np.fval := kp.fval; np.finc := kp.finc;
    np.aln := kp.aln; np.to := kp.to; np.nlink := 0;
    np.flags := kp.flags - {FlagLocal};
    IF np.table # numtab THEN INCL(np.flags, FlagLocal) END;
    kp.aln := 0; kp.to := NIL;
    Drop(kp); kp := np
  END;
  IF FlagWatch IN kp.flags THEN
    BeginRq; RoffDiag.String("renaming "); Local(kp);
    RoffDiag.String("register "); PutName(i); RoffDiag.String(" to ");
    PutName(j); TroffMsg.End
  END
END Rename;

(* casealn: makes i an alias of the register j, or of the built-in j.
   i is made local if j is local, and is the one found first
   otherwise. *)
PROCEDURE Alias*(i, j: INTEGER);
VAR op, rp: Reg; k, ro, force: INTEGER; flags: SET;
BEGIN
  op := Find(j, FALSE, 2, -1, k);
  IF op = NIL THEN
    IF k < -1 THEN (* an alias of a built-in: that built-in *)
    ELSIF IsBuiltin(j) THEN k := -j
    ELSE NoSuch(j); RETURN
    END
  END;
  IF (op # NIL) & (FlagLocal IN op.flags) THEN force := 1 ELSE force := 0 END;
  rp := Find(i, FALSE, 0, force, ro);
  IF rp # NIL THEN
    (* an alias made anew lets go of what it named, which the C keeps *)
    Unlink(rp);
    flags := rp.flags;
    IF op # NIL THEN Link(rp, op); flags := flags + op.flags
    ELSE rp.aln := k
    END;
    IF FlagWatch IN flags THEN
      BeginRq; RoffDiag.String("creating alias "); PutName(i);
      RoffDiag.String(" to ");
      (* the C reads op's flags even when op is NIL: a built-in *)
      IF op # NIL THEN Local(op) END;
      RoffDiag.String("register "); PutName(j); TroffMsg.End
    END
  END
END Alias;

(* This module's built-ins *)

PROCEDURE GetCD(VAR v: Value);
BEGIN
  v.i := numtab.regs[CD].val
END GetCD;

PROCEDURE GetFree(VAR v: Value);
BEGIN
  v.i := Free()
END GetFree;

PROCEDURE GetWarn(VAR v: Value);
BEGIN
  v.i := TroffMsg.warn
END GetWarn;

(* the built-ins, in _setn's order: names of two, then long ones *)
PROCEDURE InitBuiltins;
CONST
  Two = ".s .v .f .p .t .o .l .i .$ .A .c .n .a .h .d .u .j .w .x .y .T .V .H .k .P .L .R .z .b .F .S .X .Y";
  Long1 = ".warn .vpt .ascender .descender .fp .ss .sss .minss .lshmin .lshmax .lspmin .lspmax .letss .hlm .hlc .lc_ctype .hylang .fzoom .sentchar .transchar .breakchar .nhychar .connectchar .shc .hylen .hypp .hypp2 .hypp3 .hypp4 .padj .ev .ps .tabs .lpfx .ce .rj .brnl .brpnl .cht .cdp .in .hy .int .lt .pn .psr .sr .kc .dilev .defpenalty .ns";
  Long2 = ".adjlapenalty .adjlathreshold .adjpenalty .adjthreshold .adjthreshupr .elpchar .elppen .exhyp .lastlinestretch .letcalc .letpen .letpenlwr .letpenupr .letstren .letthreshlwr .letthreshupr .linepenalty .looseness .overrunmin .overrunpenalty .overrunthreshold .rhanglevel .wsupr .wslwr .wsmin .wscalc .wsmark .wswarn .wswarnlwr .wswarnupr lss lsn";

  PROCEDURE Add(s: ARRAY OF CHAR);
  VAR i, j: INTEGER; w: ARRAY 20 OF CHAR;
  BEGIN
    i := 0;
    WHILE s[i] # 0X DO
      j := 0;
      WHILE (s[i] # " ") & (s[i] # 0X) DO w[j] := s[i]; INC(j); INC(i) END;
      w[j] := 0X; AddBuiltin(w);
      IF s[i] = " " THEN INC(i) END
    END
  END Add;

BEGIN
  nbuiltins := 0;
  Add(Two); firstlong := nbuiltins;
  Add(Long1); Add(Long2);
  Enter(".c", GetCD); Enter(".R", GetFree); Enter(".warn", GetWarn)
END InitBuiltins;

BEGIN
  regcnt := NNames; nform := 0; nrbits := 0; frame := NIL;
  numtab := NewTable();
  Grow(numtab);
  InitBuiltins
END TroffRegs.
