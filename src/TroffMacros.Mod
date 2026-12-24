MODULE TroffMacros;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n3.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n3.c	1.181 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Steffen Nurpmeso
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
(* troff's macros, strings and diversions: their table and their
   bodies, and the requests that make, change and remove them. From
   n3.c: _growcontab, casern, gethash, maddhash, munhash, caserm, casede
   (the part after the text is copied), findmn1, _findmn, findmn,
   findmx, clrmn, finds, wbf and alloc (as Put), caseals, casewatch,
   casewatchlength, prwatch, casepm, casechop, casesubstring,
   caseindex, caseunformat and caseasciify (once their arguments are
   read), casedi's making of the diversion's entry, and rbf, pushi's
   and popi's FLAG_USED as a Reader; and n9.c's nosuch. CDDL, as they
   are. Reading the text a macro is defined with (copyb, copys)
   and reading a macro (rbf, pushi, popi) are the input's (Phase 7.3).

   A table is an array of entries, in slots, grown by 256 when no slot
   is free, with 128 hash chains through the slots named. The global
   table, contab, holds the requests too, entered first (AddRequest),
   as initcontab and longrequests put them in its first slots; a
   request is an entry with a procedure, f, and no body. A macro being
   read may have a table of its own, for local macros: the input layer
   gives it through the hook local.

   An entry's body is the C's chain of blocks in corebuf, made one
   array here: the text as tchars, ended by a 0. An alias has no body
   but the name, als, of what it names, which an alias made of an
   entry that had none renames to a hidden name (TroffNames.MakeGen),
   so that the entry and its aliases are all aliases of it; nlink
   counts them.

   In the C an entry is a struct in the table's array, cleared in
   place by clrmn, and the frames reading it are told by their contp
   being made NULL. Here each slot holds a record, and Clear puts a new
   one in the slot, so a frame that holds the old record, and its body,
   reads on, and clears the old record's FlagUsed harmlessly. *)

IMPORT SYSTEM, RoffDiag, RoffStrings, TroffChars, TroffMsg, TroffNames;

CONST
  Blk* = 128;  (* tchars in a block, BLK, for .pm's space *)
  GrowBy = 256;  (* the slots a table grows by *)

  (* flags, TroffRegs's *)
  FlagWatch = 0;  FlagString = 1;  FlagUsed = 2;  FlagDiversion = 3;
  FlagLocal = 4;
  Kept = {FlagWatch, FlagString, FlagDiversion};  (* what a new
    definition keeps of the old's flags *)

  (* what Finds is asked to do *)
  Append* = 0;  (* add to the text: app *)
  Local* = 1;  (* make it local to the macro being read: dl *)
  Divert* = 2;  (* for a diversion: diflg *)

  MbCurMax = 6;  (* glibc's MB_CUR_MAX in a UTF-8 locale *)

TYPE
  Tchar = TroffChars.Tchar;
  Request* = PROCEDURE;
  Codes* = POINTER TO ARRAY OF INTEGER;  (* ended by a 0 *)
  Tchars = POINTER TO ARRAY OF Tchar;
  Body* = POINTER TO BodyDesc;
  BodyDesc* = RECORD
    c-: Tchars;  (* the text, ended by a 0; past what is written, 0s *)
    w-: INTEGER  (* the positions ever written: c[0..w-1] *)
  END;
  Table* = POINTER TO TableDesc;
  Macro* = POINTER TO MacroDesc;
  MacroDesc* = RECORD
    rq-: INTEGER;  (* the name; 0 when free, -1 while being made *)
    f-: Request;  (* a request's action, or NIL *)
    body-: Body;  (* the text (mx), or NIL *)
    als-: INTEGER;  (* if # 0, the name of what this is an alias of *)
    nlink-: INTEGER;  (* the aliases of it *)
    flags*: SET;
    link: Macro;  (* the next in its hash chain *)
    slot-: INTEGER;  (* its place in its table *)
    table-: Table
  END;
  Slots = POINTER TO ARRAY OF Macro;
  TableDesc* = RECORD
    n-: INTEGER;  (* the slots: NM *)
    slots: Slots;
    hash: ARRAY 128 OF Macro
  END;

  (* what Finds finds, and where the text goes *)
  Def* = RECORD
    old-: Macro;  (* the definition replaced: oldmn *)
    new-: Macro;  (* the entry made: newmn *)
    apptr-: INTEGER;  (* if >= 0, the 0 that ended the text appended
      to, where the joint goes *)
    body-: Body;  (* where the text goes *)
    pos*: INTEGER;  (* and at which place: offset *)
    soff-: Macro  (* a diversion's entry, watched at its end: dip->soff,
      or the entry appended to (PLAN.md, Phase 7.2, chunk 2, #2a) *)
  END;

  (* Rewrite's filter: writes into d what it makes of t[0..n-1] *)
  Rewriter* = PROCEDURE (VAR t: ARRAY OF Tchar; n: INTEGER; VAR d: Def);

  (* a text being read, by a frame of the input: rbf from where pushi
     puts it. The C's frame names the entry, whose text a clrmn may
     free under it; here the reader holds the text. *)
  Reader* = RECORD
    m: Macro;
    body: Body;
    pos-: INTEGER;
    tty: BOOLEAN  (* .rd's reading of standard input: the C's ip of -1,
      a text always at its end *)
  END;

VAR
  contab-: Table;  (* the requests and the global macros *)
  (* local: TRUE if a macro is being read (macframe() != stk), and
     then its table in t, made if create and it has none, or NIL *)
  local*: PROCEDURE (create: BOOLEAN; VAR t: Table): BOOLEAN;
  (* what a CHAR extended function, number i, stands for: charout *)
  charOut*: PROCEDURE (i: INTEGER): Tchar;
  minus*, acute*, grave*, under*: INTEGER;  (* the codes of \-, \(aa,
    \(ga, \(ul on this device: c_minus and so on; -1 until set *)
  watchlength-: INTEGER;
  eschar*: INTEGER;  (* the escape character, as .ec sets it *)
  (* .asciify's hooks, for what the fonts and .trin own: the codes a
     ligature, code m in font f, stands for (lgrevtab[f][m]), or NIL;
     what .trin maps the code c to (trintab[c]), or 0 *)
  ligature*: PROCEDURE (f, m: INTEGER): Codes;
  trin*: PROCEDURE (c: INTEGER): INTEGER;

(* MHASH *)
PROCEDURE Hash(i: INTEGER): INTEGER;
BEGIN
  RETURN SYSTEM.VAL(INTEGER, (SYSTEM.VAL(SET, ASH(i, -6))
    / SYSTEM.VAL(SET, i)) * {0..6})
END Hash;

PROCEDURE NewTable*(): Table;
VAR t: Table; i: INTEGER;
BEGIN
  NEW(t); t.n := 0; t.slots := NIL;
  FOR i := 0 TO 127 DO t.hash[i] := NIL END;
  RETURN t
END NewTable;

PROCEDURE NewEntry(t: Table; i: INTEGER): Macro;
VAR p: Macro;
BEGIN
  NEW(p); p.rq := 0; p.f := NIL; p.body := NIL; p.als := 0; p.nlink := 0;
  p.flags := {}; p.link := NIL; p.slot := i; p.table := t;
  RETURN p
END NewEntry;

(* Adds free slots to t: GrowBy to contab, as the C does; a macro's
   table of local macros starts at 4 and doubles, since most hold one
   or two, and their 256 entries each were a twentieth of nroff's time
   on a document whose macros make local ones (Phase 14.2). Unlike the
   C, it moves nothing. *)
PROCEDURE Grow(t: Table);
VAR new: Slots; i, by: INTEGER;
BEGIN
  IF t = contab THEN by := GrowBy
  ELSIF t.n = 0 THEN by := 4
  ELSE by := t.n
  END;
  NEW(new, t.n + by);
  FOR i := 0 TO t.n - 1 DO new[i] := t.slots[i] END;
  FOR i := t.n TO t.n + by - 1 DO new[i] := NewEntry(t, i) END;
  t.slots := new; t.n := t.n + by
END Grow;

(* The entry in slot i of contab *)
PROCEDURE Get*(i: INTEGER): Macro;
BEGIN
  RETURN contab.slots[i]
END Get;

(* gethash: p's table, if it is contab or the table of the macro being
   read, whose chains can be changed; NIL otherwise *)
PROCEDURE Chains(p: Macro): Table;
VAR t: Table;
BEGIN
  IF p.table = contab THEN RETURN contab
  ELSIF (local # NIL) & local(FALSE, t) & (t = p.table) THEN RETURN t
  END;
  RETURN NIL
END Chains;

(* maddhash *)
PROCEDURE Chain(p: Macro);
VAR t: Table; h: INTEGER;
BEGIN
  IF p.rq # 0 THEN
    t := Chains(p);
    IF t # NIL THEN
      h := Hash(p.rq); p.link := t.hash[h]; t.hash[h] := p
    END
  END
END Chain;

(* munhash *)
PROCEDURE Unhash(p: Macro);
VAR t: Table; q, prev: Macro; h: INTEGER;
BEGIN
  IF p.rq # 0 THEN
    t := Chains(p);
    IF t # NIL THEN
      h := Hash(p.rq); q := t.hash[h]; prev := NIL;
      WHILE (q # NIL) & (q # p) DO prev := q; q := q.link END;
      IF q # NIL THEN
        IF prev = NIL THEN t.hash[h] := p.link ELSE prev.link := p.link END;
        p.link := NIL
      END
    END
  END
END Unhash;

(* Enters the request name, with its action f, in the next slot of
   contab, as troff's start does for each of initcontab and
   longrequests, in their order *)
PROCEDURE AddRequest*(name: ARRAY OF CHAR; f: Request);
VAR k: INTEGER; p: Macro;
BEGIN
  k := 0;
  WHILE (k < contab.n) & (contab.slots[k].rq # 0) DO INC(k) END;
  IF k = contab.n THEN Grow(contab) END;
  p := contab.slots[k]; p.rq := TroffNames.Make(name); p.f := f;
  Chain(p)
END AddRequest;

(* Sets the action of p, a request, to f, for the layers above, which
   fill in the requests troff's start entered *)
PROCEDURE SetRequest*(p: Macro; f: Request);
BEGIN
  ASSERT((p.f # NIL) & (f # NIL));
  p.f := f
END SetRequest;

(* Finding *)

(* findmn1: i in t, following aliases if als *)
PROCEDURE Find1(t: Table; i: INTEGER; als: BOOLEAN): Macro;
VAR p: Macro;
BEGIN
  p := t.hash[Hash(i)];
  WHILE p # NIL DO
    IF p.rq = i THEN
      IF als & (p.als # 0) THEN RETURN Find1(t, p.als, als) END;
      RETURN p
    END;
    p := p.link
  END;
  RETURN NIL
END Find1;

(* _findmn: i among the local macros of the macro being read, then, if
   not forcelocal, among the global ones *)
PROCEDURE Find*(i: INTEGER; als, forcelocal: BOOLEAN): Macro;
VAR t: Table; p: Macro; in: BOOLEAN;
BEGIN
  t := NIL; in := (local # NIL) & local(FALSE, t);
  IF forcelocal OR in & (t # NIL) THEN
    IF t = NIL THEN RETURN NIL END;
    p := Find1(t, i, als);
    IF p # NIL THEN RETURN p END;
    IF forcelocal THEN RETURN NIL END
  END;
  RETURN Find1(contab, i, als)
END Find;

(* findmn: what i names, its aliases followed *)
PROCEDURE FindMn*(i: INTEGER): Macro;
BEGIN
  RETURN Find(i, TRUE, FALSE)
END FindMn;

(* findmx: the same among the global ones only *)
PROCEDURE FindMx*(i: INTEGER): Macro;
BEGIN
  RETURN Find1(contab, i, TRUE)
END FindMx;

(* Messages *)

PROCEDURE PutName(i: INTEGER);
VAR n: RoffStrings.String;
BEGIN
  n := TroffNames.Name(i); RoffDiag.String(n^)
END PutName;

(* errprint's "%s: ", the request being done, beginning a message *)
PROCEDURE BeginRq;
BEGIN
  TroffMsg.Begin; PutName(TroffNames.lastrq); RoffDiag.String(": ")
END BeginRq;

PROCEDURE PutLocal(p: Macro);
BEGIN
  IF FlagLocal IN p.flags THEN RoffDiag.String("local ") END
END PutLocal;

(* "string", "diversion" or "macro", as p is *)
PROCEDURE Kind(p: Macro);
BEGIN
  IF FlagString IN p.flags THEN RoffDiag.String("string")
  ELSIF FlagDiversion IN p.flags THEN RoffDiag.String("diversion")
  ELSE RoffDiag.String("macro")
  END
END Kind;

(* nosuch *)
PROCEDURE NoSuch*(rq: INTEGER);
BEGIN
  IF (rq # 0) & (rq # TroffChars.Right)
      & (rq # TroffChars.Pair(TroffChars.Right, TroffChars.Right))
      & TroffMsg.Warns(TroffMsg.WarnMac) THEN
    TroffMsg.Begin; PutName(rq); RoffDiag.String(": no such request");
    TroffMsg.End
  END
END NoSuch;

(* Bodies *)

PROCEDURE NewBody(): Body;
VAR b: Body;
BEGIN
  NEW(b); NEW(b.c, Blk); b.w := 0;
  RETURN b
END NewBody;

(* wbf: puts c in d's body at d.pos, and goes on *)
PROCEDURE Put*(VAR d: Def; c: Tchar);
VAR new: Tchars; i, n: INTEGER; b: Body;
BEGIN
  b := d.body;
  IF b # NIL THEN
    n := SHORT(LEN(b.c^));
    IF d.pos >= n THEN
      NEW(new, 2 * n);
      FOR i := 0 TO n - 1 DO new[i] := b.c[i] END;
      FOR i := n TO 2 * n - 1 DO new[i] := 0 END;
      b.c := new
    END;
    b.c[d.pos] := c; INC(d.pos);
    IF d.pos > b.w THEN b.w := d.pos END
  END
END Put;

(* The blocks the C's body would take: one is taken first, and another
   each time the text reaches the end of one *)
PROCEDURE Blocks*(b: Body): INTEGER;
BEGIN
  RETURN b.w DIV Blk + 1
END Blocks;

(* Removing *)

(* clrmn: frees p's slot, telling if it is being read *)
PROCEDURE Clear*(p: Macro);
BEGIN
  IF p # NIL THEN
    IF (FlagUsed IN p.flags) & TroffMsg.Warns(TroffMsg.WarnMac) THEN
      TroffMsg.Begin; RoffDiag.String("Macro "); PutName(p.rq);
      RoffDiag.String(" removed while in use"); TroffMsg.End
    END;
    Unhash(p);
    IF p.table.slots[p.slot] = p THEN
      p.table.slots[p.slot] := NewEntry(p.table, p.slot)
    END;
    p.rq := 0; p.f := NIL; p.als := 0; p.nlink := 0; p.link := NIL;
    p.flags := {}  (* the C's memset, which a diversion's end, watching
      its entry, sees *)
  END
END Clear;

(* If p, about to be cleared, is an alias, takes one from the links of
   what it names, clearing that when none are left, as caserm does.
   The C's .als and .rn clear an alias with no more ado, and what it
   named then keeps its body for ever. *)
PROCEDURE Release(als: INTEGER; local: BOOLEAN);
VAR q: Macro;
BEGIN
  IF als # 0 THEN
    q := Find(als, TRUE, local);
    IF q # NIL THEN
      DEC(q.nlink);
      IF q.nlink <= 0 THEN Clear(q) END
    END
  END
END Release;

(* Defining *)

(* finds: begins the definition of mn, setting d. als: give it a body
   (the C's als, which has nothing to do with aliases); globonly:
   refuse to make it local. FALSE if it is refused. With Append, if mn
   has a body, the text goes on after it, and d.old and d.new are NIL. *)
PROCEDURE Finds*(mn: INTEGER; als, globonly: BOOLEAN; how: SET;
  VAR d: Def): BOOLEAN;
VAR flags: SET; t: Table; p: Macro; k: INTEGER; c: Tchar;
  dl, diflg: BOOLEAN; b: Body;
BEGIN
  dl := Local IN how; diflg := Divert IN how;
  d.old := Find(mn, als, dl); d.new := NIL; d.apptr := -1;
  d.body := NIL; d.pos := 0; d.soff := NIL;
  flags := {};
  IF d.old # NIL THEN flags := d.old.flags END;
  IF globonly & (dl OR (d.old # NIL) & (FlagLocal IN d.old.flags)) THEN
    TroffMsg.Begin; RoffDiag.String("refusing to create local ");
    IF diflg OR (d.old # NIL) & (FlagDiversion IN d.old.flags) THEN
      RoffDiag.String("diversion")
    ELSE RoffDiag.String("macro")
    END;
    RoffDiag.Char(" "); PutName(mn); TroffMsg.End;
    RETURN FALSE
  END;
  IF (Append IN how) & (d.old # NIL) & (d.old.body # NIL) THEN
    b := d.old.body; k := 0;
    LOOP
      c := b.c[k];
      IF c = 0 THEN EXIT END;
      IF ~diflg & TroffChars.IsTail(c) THEN
        b.c[k] := TroffChars.Without(c, TroffChars.TailBit)
      END;
      INC(k)
    END;
    d.apptr := k; d.body := b; d.pos := k;
    IF ~diflg THEN INC(d.pos) END;
    d.old := NIL
  ELSE
    IF (d.old # NIL) & (FlagLocal IN d.old.flags) THEN dl := TRUE END;
    t := NIL;
    IF ~(dl & (local # NIL) & local(TRUE, t)) OR (t = NIL) THEN
      dl := FALSE; t := contab
    END;
    k := 0;
    WHILE (k < t.n) & (t.slots[k].rq # 0) DO INC(k) END;
    IF k = t.n THEN Grow(t) END;
    d.old := Find(mn, als, dl);
    p := t.slots[k]; d.new := p;
    IF als THEN p.body := NewBody(); d.body := p.body END;
    IF ~diflg THEN
      IF d.old = NIL THEN p.rq := -1 END
    ELSE
      p.rq := mn; Chain(p)
    END;
    p.flags := flags * Kept;
    IF dl THEN INCL(p.flags, FlagLocal) END
  END;
  RETURN TRUE
END Finds;

(* casewhile's alloc: an entry in no table, for a loop's text, which
   d then writes from its start. Its frame names it (LOOP); nothing
   else can, so nothing clears it. *)
PROCEDURE NewText*(VAR d: Def): Macro;
VAR p: Macro;
BEGIN
  p := NewEntry(NIL, -1); p.body := NewBody();
  d.old := NIL; d.new := p; d.apptr := -1; d.body := p.body; d.pos := 0;
  d.soff := NIL;
  RETURN p
END NewText;

PROCEDURE ^ PrWatch*(p: Macro; rq: INTEGER; prc: BOOLEAN);

(* Moves the text appended in d down over the 0 at d.apptr *)
PROCEDURE Splice(VAR d: Def);
VAR b: Body; k: INTEGER;
BEGIN
  b := d.body;
  FOR k := d.apptr TO b.w - 2 DO b.c[k] := b.c[k+1] END;
  DEC(b.w); b.c[b.w] := 0
END Splice;

(* casede's end, once the text of i is copied into d: names the new
   entry and lets the old go; string: a string (ds), not a macro.

   Text appended was written after the 0 that ended the old, so that
   the old, read while the new is (.as s \*s), ends there. The C then
   makes that 0 an IMP, a joint that .substring, .index and .chop
   count; here the new text is moved down over it, so the body is as
   if it had been defined at once (PLAN.md, Phase 7.2, #1a), before
   the watch message, which so shows the whole text (#2a). A reader
   still in the old text reads on into the new, as in the C. *)
PROCEDURE Done*(VAR d: Def; i: INTEGER; string: BOOLEAN);
VAR k, nlink: INTEGER;
BEGIN
  IF (d.old # NIL) & (d.old.nlink > 0) THEN
    k := d.old.rq; nlink := d.old.nlink
  ELSE
    k := i; nlink := 0
  END;
  Clear(d.old);
  IF d.new # NIL THEN
    IF d.new.rq # 0 THEN Unhash(d.new) END;
    d.new.rq := k; d.new.nlink := nlink;
    EXCL(d.new.flags, FlagDiversion);
    IF string THEN INCL(d.new.flags, FlagString)
    ELSE EXCL(d.new.flags, FlagString)
    END;
    Chain(d.new);
    PrWatch(d.new, i, TRUE)
  ELSIF d.apptr >= 0 THEN
    Splice(d);
    PrWatch(FindMn(i), i, TRUE)
  END
END Done;

(* The requests *)

(* casern: renames i to j, which is cleared first. .rn x x does
   nothing: the C clears x, then names its empty slot x. *)
PROCEDURE Rename*(i, j: INTEGER);
VAR p, q: Macro;
BEGIN
  p := Find(i, FALSE, FALSE);
  IF p = NIL THEN NoSuch(i); RETURN END;
  IF j = i THEN RETURN END;
  q := Find(j, FALSE, FlagLocal IN p.flags);
  IF q # NIL THEN
    Release(q.als, FlagLocal IN q.flags);
    (* the Release may have cleared p, if q was its last alias *)
    Clear(q)
  END;
  IF (j # 0) & (p.rq = i) THEN
    Unhash(p); p.rq := j; Chain(p);
    IF FlagWatch IN p.flags THEN
      BeginRq; PutLocal(p); PutName(i); RoffDiag.String(" renamed to ");
      PutName(j); TroffMsg.End
    END
  END
END Rename;

(* caserm, for one name j *)
PROCEDURE Remove*(j: INTEGER);
VAR p, q: Macro;
BEGIN
  IF j <= 0 THEN RETURN END;
  p := Find(j, FALSE, FALSE);
  IF p = NIL THEN RETURN END;
  IF p.als # 0 THEN
    q := Find(j, TRUE, FlagLocal IN p.flags);
    IF q # NIL THEN
      DEC(q.nlink);
      IF q.nlink <= 0 THEN Clear(q) END
    END
  END;
  IF p.nlink > 0 THEN DEC(p.nlink) END;
  IF FlagWatch IN p.flags THEN
    BeginRq; PutLocal(p); PutName(j); RoffDiag.String(" removed");
    TroffMsg.End
  END;
  IF p.nlink <= 0 THEN Clear(p) END
END Remove;

(* caseals: makes i an alias of j. j, if it has no aliases yet, is
   renamed to a hidden name and made an alias of that, so i and j are
   both aliases of the one entry. If j is an alias already, i is made
   an alias of the entry j names, as groff does, so that it outlives
   j; the C (_t = j) makes it an alias of the name j, and so lost when
   j is removed (PLAN.md, Phase 7.4, chunk 5, #1b). *)
PROCEDURE Alias*(i, j: INTEGER);
VAR p: Macro; d: Def; t, oldals: INTEGER; dl, oldlocal: BOOLEAN;
  flags: SET;
BEGIN
  p := FindMn(j);
  IF p = NIL THEN NoSuch(j); RETURN END;
  dl := FALSE;
  IF p.nlink = 0 THEN
    Unhash(p); t := TroffNames.MakeGen(); p.rq := t; Chain(p);
    IF FlagLocal IN p.flags THEN dl := TRUE END;
    IF dl THEN
      IF Finds(j, FALSE, FALSE, {Local}, d) & (d.new # NIL) THEN
        d.new.als := t; d.new.rq := j; Chain(d.new); p.nlink := 1
      END
    ELSIF Finds(j, FALSE, FALSE, {}, d) & (d.new # NIL) THEN
      d.new.als := t; d.new.rq := j; Chain(d.new); p.nlink := 1
    END
  ELSE
    t := p.rq
  END;
  IF FlagLocal IN p.flags THEN dl := TRUE END;
  IF dl THEN
    IF ~Finds(i, FALSE, FALSE, {Local}, d) THEN RETURN END
  ELSIF ~Finds(i, FALSE, TRUE, {}, d) THEN RETURN
  END;
  flags := {};
  IF (d.old # NIL) & (d.new # NIL) THEN flags := d.old.flags + d.new.flags END;
  flags := flags * Kept;
  oldals := 0; oldlocal := FALSE;
  IF d.old # NIL THEN
    oldals := d.old.als; oldlocal := FlagLocal IN d.old.flags
  END;
  Clear(d.old);
  IF d.new # NIL THEN
    IF d.new.rq # 0 THEN Unhash(d.new) END;
    d.new.als := t; d.new.rq := i; d.new.flags := d.new.flags + flags;
    Chain(d.new);
    p := FindMn(j); INC(p.nlink);
    (* i, if it was an alias, lets go of what it named, which the C
       keeps; after the link is added, so that .als a a keeps a *)
    Release(oldals, oldlocal);
    IF FlagWatch IN flags THEN
      (* the C gives its format's arguments out of order (PLAN.md,
         Phase 7.2, #5a) *)
      BeginRq; RoffDiag.String("creating alias "); PutName(i);
      RoffDiag.String(" to "); PutLocal(p); Kind(p); RoffDiag.Char(" ");
      PutName(j); TroffMsg.End
    END
  END
END Alias;

(* casewatch, casewatch(1), for one name j: watches it, or no longer;
   a name not there is made, empty, to be watched *)
PROCEDURE Watch*(j: INTEGER; on: BOOLEAN);
VAR p: Macro; d: Def;
BEGIN
  p := FindMn(j);
  IF p = NIL THEN
    IF ~Finds(j, FALSE, FALSE, {}, d) OR (d.new = NIL) THEN RETURN END;
    IF d.new.rq # 0 THEN Unhash(d.new) END;
    d.new.rq := j; Chain(d.new); p := d.new
  END;
  IF on THEN INCL(p.flags, FlagWatch) ELSE EXCL(p.flags, FlagWatch) END
END Watch;

(* casewatchlength, once its number is read *)
PROCEDURE SetWatchLength*(i: INTEGER);
BEGIN
  IF i < 0 THEN i := 0 END;
  watchlength := i
END SetWatchLength;

(* Puts the code k in UTF-8, as wctomb in glibc's UTF-8 locales, at
   buf[j], j moved past it: up to six bytes, for codes to 7FFFFFFFH.
   FALSE, with nothing put, if it is not a character: a surrogate, or
   negative. *)
PROCEDURE PutUtf8*(k: INTEGER; VAR buf: ARRAY OF CHAR; VAR j: INTEGER)
  : BOOLEAN;
VAR n, lead, m: INTEGER;
BEGIN
  IF (k < 0) OR (k >= 0D800H) & (k < 0E000H) THEN RETURN FALSE
  ELSIF k < 80H THEN buf[j] := CHR(k); INC(j); RETURN TRUE
  ELSIF k < 800H THEN n := 2; lead := 0C0H
  ELSIF k < 10000H THEN n := 3; lead := 0E0H
  ELSIF k < 200000H THEN n := 4; lead := 0F0H
  ELSIF k < 4000000H THEN n := 5; lead := 0F8H
  ELSE n := 6; lead := 0FCH
  END;
  FOR m := n - 1 TO 1 BY -1 DO
    buf[j + m] := CHR(80H + k MOD 40H); k := k DIV 40H
  END;
  buf[j] := CHR(lead + k); INC(j, n);
  RETURN TRUE
END PutUtf8;

(* prwatch: tells that p, named rq (or its own name if 0), is defined
   anew, if it is watched; with prc and a watchlength over 10, with the
   start of its text *)
PROCEDURE PrWatch*(p: Macro; rq: INTEGER; prc: BOOLEAN);
CONST
  Prtab = "a       btn     {}& %ce !      ~";  (* prtab, " " for 0 *)
VAR buf: POINTER TO ARRAY OF CHAR; c: Tchar; j, k, pos: INTEGER;
  tab: ARRAY 33 OF CHAR; more: BOOLEAN;
BEGIN
  IF p = NIL THEN RETURN END;
  IF rq = 0 THEN rq := p.rq END;
  IF FlagWatch IN p.flags THEN
    IF (watchlength <= 10) OR ~prc THEN
      BeginRq; PutLocal(p); Kind(p); RoffDiag.Char(" "); PutName(rq);
      RoffDiag.String(" redefined"); TroffMsg.End;
      RETURN
    END;
    tab := Prtab;
    NEW(buf, watchlength + 8);
    j := 0; pos := 0; more := p.body # NIL;
    (* a watched entry has a body if it was defined; the C reads a
       watched name made by .watch, with none, from corebuf's start,
       where the environments are *)
    WHILE more & (p.body.c[pos] # 0) DO
      c := p.body.c[pos]; INC(pos);
      WHILE TroffChars.IsXFunc(c, TroffChars.Char) & (charOut # NIL) DO
        c := charOut(TroffChars.Sbits(c))
      END;
      k := TroffChars.Cbits(c);
      IF TroffChars.IsCopy(c) & PutUtf8(k, buf^, j) THEN
      ELSIF TroffChars.IsMot(c) THEN buf[j] := "?"; INC(j)
      ELSIF k < 7FH THEN
        IF (k >= 20H) THEN buf[j] := CHR(k); INC(j)
        ELSIF TroffChars.IsTrans(c) THEN
          buf[j] := "\"; buf[j+1] := ")"; INC(j, 2)
        ELSIF (tab[k] # " ") OR (k = 23) THEN  (* prtab's one space *)
          buf[j] := "\"; buf[j+1] := tab[k]; INC(j, 2)
        ELSE
          buf[j] := "^"; buf[j+1] := CHR(k + 40H); INC(j, 2)
        END
      ELSIF k = acute THEN buf[j] := "'"; INC(j)
      ELSIF k = grave THEN buf[j] := "`"; INC(j)
      ELSIF k = under THEN buf[j] := "_"; INC(j)
      ELSIF k = minus THEN buf[j] := "-"; INC(j)  (* the C compares j,
        the place in buf, with these two (PLAN.md, Phase 7.2, #4a) *)
      ELSE buf[j] := "?"; INC(j)
      END;
      IF j >= watchlength - 5 - MbCurMax THEN
        buf[j] := "."; buf[j+1] := "."; buf[j+2] := "."; INC(j, 3);
        more := FALSE
      END
    END;
    buf[j] := 0X;
    BeginRq; PutLocal(p); Kind(p); RoffDiag.Char(" "); PutName(rq);
    RoffDiag.String(" redefined to "); RoffDiag.Char(22X);
    RoffDiag.String(buf^); RoffDiag.Char(22X); TroffMsg.End
  END
END PrWatch;

(* casepm: tells of the global macros and aliases, each with the
   blocks its text takes, and then their totals; only the totals if
   tot *)
PROCEDURE Pm*(tot: BOOLEAN);
VAR i, k, cnt, tcnt, kk: INTEGER; p, q: Macro;
BEGIN
  cnt := 0; tcnt := 0; kk := 0;
  FOR i := 0 TO contab.n - 1 DO
    p := contab.slots[i];
    IF (p.rq = 0) OR (p.body = NIL) THEN
      IF p.als # 0 THEN q := FindMx(p.rq) ELSE q := NIL END;
      IF (q = NIL) OR (q.rq = 0) OR (q.body = NIL) THEN p := NIL END
    END;
    IF p # NIL THEN
      INC(tcnt);
      IF (p.als = 0) & (p.body # NIL) THEN k := Blocks(p.body); INC(cnt)
      ELSE k := 0
      END;
      INC(kk, k);
      IF ~tot & (p.nlink = 0) THEN
        RoffDiag.Start; PutName(p.rq); RoffDiag.Char(" "); RoffDiag.Int(k);
        RoffDiag.Ln; RoffDiag.End
      END
    END
  END;
  RoffDiag.Start; RoffDiag.String("pm: total "); RoffDiag.Int(tcnt);
  RoffDiag.String(", macros "); RoffDiag.Int(cnt);
  RoffDiag.String(", space "); RoffDiag.Int(kk); RoffDiag.Ln;
  RoffDiag.End
END Pm;

(* Changing a text in place, or making it anew *)

(* casesubstring's and caseunformat's end, once the new text of i is
   written into d: as Done, but the flags are left as Finds made them *)
PROCEDURE Renew(VAR d: Def; i: INTEGER);
VAR k, nlink: INTEGER;
BEGIN
  IF (d.old # NIL) & (d.old.nlink > 0) THEN
    k := d.old.rq; nlink := d.old.nlink
  ELSE
    k := i; nlink := 0
  END;
  Clear(d.old);
  IF d.new # NIL THEN
    IF d.new.rq # 0 THEN Unhash(d.new) END;
    d.new.rq := k; d.new.nlink := nlink; Chain(d.new);
    PrWatch(d.new, i, TRUE)
  END
END Renew;

(* What i names, with a text, or NIL, with nosuch's message *)
PROCEDURE Text(i: INTEGER): Macro;
VAR p: Macro;
BEGIN
  p := FindMn(i);
  IF (p = NIL) OR (p.body = NIL) THEN NoSuch(i); p := NIL END;
  RETURN p
END Text;

(* The length of a text, to its 0 *)
PROCEDURE Length(b: Body): INTEGER;
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE b.c[k] # 0 DO INC(k) END;
  RETURN k
END Length;

(* A copy of the text of b, to its 0 *)
PROCEDURE Copy(b: Body; VAR n: INTEGER): Tchars;
VAR t: Tchars; k: INTEGER;
BEGIN
  n := Length(b); NEW(t, n + 1);
  FOR k := 0 TO n DO t[k] := b.c[k] END;
  RETURN t
END Copy;

(* casechop: cuts the last tchar of i's text, in place, so that those
   reading it see the text cut *)
PROCEDURE Chop*(i: INTEGER);
VAR p: Macro; k: INTEGER;
BEGIN
  p := Text(i);
  IF p # NIL THEN
    k := Length(p.body);
    IF k > 0 THEN p.body.c[k-1] := 0 END;
    PrWatch(p, i, TRUE)
  END
END Chop;

(* casesubstring: makes i's text its tchars n1 to n2, counted from 0;
   one below 0 counts from the end, -1 the last; n2 is -1 if not
   given. Those reading the old text read on in it. *)
PROCEDURE Substring*(i, n1, n2: INTEGER);
VAR p: Macro; t: Tchars; d: Def; j, k: INTEGER; st: BOOLEAN;
BEGIN
  p := Text(i);
  IF p # NIL THEN
    t := Copy(p.body, k);
    IF Finds(i, TRUE, FALSE, {}, d) THEN
      IF n1 < 0 THEN n1 := k + n1 END;
      IF n2 < 0 THEN n2 := k + n2 END;
      IF (n1 >= 0) OR (n2 >= 0) THEN
        IF n2 < n1 THEN j := n1; n1 := n2; n2 := j END;
        st := FALSE; j := 0;
        WHILE j < k DO
          IF j >= n1 THEN st := TRUE END;
          IF st THEN
            Put(d, t[j]);
            IF j >= n2 THEN j := k END
          END;
          INC(j)
        END
      END;
      Put(d, 0);
      Renew(d, i)
    END
  END
END Substring;

(* caseunformat's frame: i's text, copied, written again through f
   into i, made anew (finds), as a new definition of it; nosuch's
   message if i has no text *)
PROCEDURE Rewrite*(i: INTEGER; f: Rewriter);
VAR p: Macro; t: Tchars; d: Def; k: INTEGER;
BEGIN
  p := Text(i);
  IF p # NIL THEN
    t := Copy(p.body, k);
    IF Finds(i, TRUE, FALSE, {}, d) THEN
      f(t^, k, d);
      Put(d, 0);
      Renew(d, i)
    END
  END
END Rewrite;

(* caseindex: the place of the first s[0..ns-1] in i's text, compared
   by their characters (cbits), in n, by Knuth, Morris and Pratt's
   search; -1 if it is not there, or if there is no string (ns < 0).
   FALSE, with nosuch's message, if i has no text. The C makes its
   table one place off, and so misses a match that overlaps itself
   ("aab" in "aaab"); here the table is the right one (PLAN.md, Phase
   7.2, chunk 2, #1a). *)
PROCEDURE Index*(i: INTEGER; s: ARRAY OF INTEGER; ns: INTEGER;
  VAR n: INTEGER): BOOLEAN;
VAR p: Macro; np: POINTER TO ARRAY OF INTEGER; k, j, pos: INTEGER;
  c: Tchar;
BEGIN
  p := Text(i);
  IF p = NIL THEN RETURN FALSE END;
  IF ns < 0 THEN n := -1; RETURN TRUE END;
  (* np[k]: the longest proper prefix of s[0..k-1] that ends it, where
     to go on when s[k] doesn't match *)
  NEW(np, ns + 1); np[0] := -1; k := 0; j := -1;
  WHILE k < ns DO
    WHILE (j >= 0) & (s[k] # s[j]) DO j := np[j] END;
    INC(k); INC(j); np[k] := j
  END;
  j := 0; n := 0; pos := 0;
  LOOP
    c := p.body.c[pos];
    IF (c = 0) OR (j >= ns) THEN EXIT END;
    INC(pos);
    WHILE (j >= 0) & (TroffChars.Cbits(c) # s[j]) DO j := np[j] END;
    INC(j); INC(n)
  END;
  IF j = ns THEN n := n - ns ELSE n := -1 END;
  RETURN TRUE
END Index;

(* caseunformat, and caseasciify if asciify: makes i's text anew with
   its formatting taken out: adjusted spaces become spaces, motions
   and the extended functions of spacing go; a hyphen troff put in,
   marked HYPHED, goes with the rest of its line, so that the word is
   whole again. asciify also takes the fonts and sizes from the
   characters, spells out ligatures and the characters of .char, and
   maps them by .trin. *)
PROCEDURE Unformat*(i: INTEGER; asciify: BOOLEAN);
VAR p: Macro; t: Tchars; d: Def; c: Tchar; j, k, m, f, ns: INTEGER;
  noout, skip: BOOLEAN; lig: Codes;
BEGIN
  p := Text(i);
  IF (p # NIL) & Finds(i, TRUE, FALSE, {}, d) THEN
    t := Copy(p.body, ns);
    noout := FALSE; c := 0; j := 0;
    WHILE j < ns DO
      (* c is still the tchar before, as the C has it *)
      IF ~TroffChars.IsMot(c) & (TroffChars.Cbits(c) = 0AH) THEN
        noout := FALSE
      ELSIF (j + 1 < ns) & TroffChars.IsXFunc(t[j+1], TroffChars.Hyphed)
      THEN
        noout := TRUE
      END;
      c := t[j]; skip := FALSE;
      WHILE asciify & TroffChars.IsXFunc(c, TroffChars.Char)
          & (charOut # NIL) DO
        c := charOut(TroffChars.Sbits(c))
      END;
      IF TroffChars.IsAdjSpc(c) THEN
        IF TroffChars.Cbits(c) = TroffChars.WordSp THEN
          c := TroffChars.SetCbits(c, ORD(" "))
        END;
        c := TroffChars.Without(c, TroffChars.AdjBit)
      ELSIF (c = TroffChars.WordSp) OR (c = TroffChars.Flss) THEN
        (* and the tchar after it, its width *)
        INC(j); skip := TRUE
      ELSIF TroffChars.Cbits(c) = TroffChars.XFunc THEN
        CASE TroffChars.Fbits(c) OF
        | TroffChars.FldMark:
          c := TroffChars.Sbits(c);
          IF c = 0 THEN skip := TRUE END
        | TroffChars.LetSp, TroffChars.NLetSp, TroffChars.LetSh,
          TroffChars.NLetSh, TroffChars.Indent:
          skip := TRUE
        ELSE
        END
      ELSIF TroffChars.IsAdjMot(c) THEN skip := TRUE
      ELSIF TroffChars.Cbits(c) = TroffChars.Presc THEN
        IF ~noout THEN Put(d, eschar); Put(d, ORD("e")) END;
        skip := TRUE
      END;
      IF ~skip & asciify & ~TroffChars.IsMot(c)
          & (TroffChars.Cbits(c) # TroffChars.Slant) THEN
        m := TroffChars.Cbits(c); f := TroffChars.Fbits(c); lig := NIL;
        IF TroffChars.IsLig(c) & (ligature # NIL) THEN
          lig := ligature(f, m)
        END;
        IF lig # NIL THEN
          k := 0;
          WHILE lig[k] # 0 DO
            IF ~noout THEN Put(d, lig[k]) END;
            INC(k)
          END;
          skip := TRUE
        ELSE
          c := m
        END
      END;
      (* the C looks a slant, with its other bits, up in trintab too,
         past its end *)
      IF ~skip & asciify & ~TroffChars.IsMot(c)
          & (c = TroffChars.Cbits(c)) & (trin # NIL) THEN
        k := trin(SHORT(c));
        IF k # 0 THEN c := k END
      END;
      IF ~skip & ~noout THEN Put(d, c) END;
      INC(j)
    END;
    Put(d, 0);
    Renew(d, i)
  END
END Unformat;

(* Diversions *)

(* casedi's start of the diversion i, appended to (.da) if append,
   once a diversion before it, if any, has had its 0 written: makes
   its entry, or finds the text to append to, setting d, where the
   output goes; FALSE if it is refused. d.soff is the entry watched at
   the end (EndDiversion). The C watches only an entry made: appending
   to a text, it has none, and .da is never watched; here the entry
   appended to is watched at the end, as for .am (PLAN.md, Phase 7.2,
   chunk 2, #2a). *)
PROCEDURE Diversion*(i: INTEGER; append: BOOLEAN; VAR d: Def): BOOLEAN;
VAR how: SET; j, nlink: INTEGER;
BEGIN
  how := {Divert};
  IF append THEN INCL(how, Append) END;
  IF ~Finds(i, TRUE, TRUE, how, d) THEN RETURN FALSE END;
  IF d.apptr >= 0 THEN d.soff := FindMn(i); RETURN TRUE END;
  IF (d.new # NIL) & (d.old # NIL) & (d.old.nlink > 0) THEN
    nlink := d.old.nlink; Unhash(d.new); j := d.old.rq
  ELSE
    j := i; nlink := 0
  END;
  Clear(d.old);
  IF d.new # NIL THEN
    d.new.rq := j; d.new.nlink := nlink;
    EXCL(d.new.flags, FlagString); INCL(d.new.flags, FlagDiversion);
    IF i # j THEN Chain(d.new) END;
    PrWatch(d.new, i, FALSE)
  END;
  d.soff := d.new;
  RETURN TRUE
END Diversion;

(* casedi's end of the diversion i, begun in d: its 0, and the watch
   message. An entry removed in the meantime has lost its flags, and
   is not watched. *)
PROCEDURE EndDiversion*(VAR d: Def; i: INTEGER);
BEGIN
  Put(d, 0);
  PrWatch(d.soff, i, TRUE)
END EndDiversion;

(* Reading *)

(* pushi of p's text, with FLAG_USED *)
PROCEDURE Open*(VAR r: Reader; p: Macro);
BEGIN
  r.m := p; r.body := p.body; r.pos := 0; r.tty := FALSE;
  INCL(p.flags, FlagUsed)
END Open;

(* p's text read with no FLAG_USED, as rbf reads it for ptyon (\Y):
   the reader is not closed *)
PROCEDURE OpenText*(VAR r: Reader; p: Macro);
BEGIN
  r.m := p; r.body := p.body; r.pos := 0; r.tty := FALSE
END OpenText;

(* The next tchar, or 0 at the end, where the reader stays *)
PROCEDURE Read*(VAR r: Reader): Tchar;
VAR c: Tchar;
BEGIN
  IF r.tty THEN RETURN 0 END;
  c := r.body.c[r.pos];
  IF c # 0 THEN INC(r.pos) END;
  RETURN c
END Read;

(* popi's: p no longer FLAG_USED, though an outer reader of it may
   read on, as in the C *)
PROCEDURE Close*(VAR r: Reader);
BEGIN
  EXCL(r.m.flags, FlagUsed); r.m := NIL; r.body := NIL
END Close;

(* TRUE if r is at its text's end, a 0 next: the C's rbf0(ip) == 0 *)
PROCEDURE AtEnd*(VAR r: Reader): BOOLEAN;
BEGIN
  RETURN r.tty OR (r.body.c[r.pos] = 0)
END AtEnd;

(* TRUE if r reads a text: the C's ip # 0 *)
PROCEDURE Reading*(VAR r: Reader): BOOLEAN;
BEGIN
  RETURN (r.body # NIL) OR r.tty
END Reading;

(* r reads nothing, the C's ip = 0, its text's flags left as they are:
   a copy of r may read on *)
PROCEDURE Stop*(VAR r: Reader);
BEGIN
  r.m := NIL; r.body := NIL; r.pos := 0; r.tty := FALSE
END Stop;

(* r reads standard input, for .rd: the C's ip of -1. Read gives 0, as
   at a text's end, and the input reads on from standard input. *)
PROCEDURE OpenTty*(VAR r: Reader);
BEGIN
  Stop(r); r.tty := TRUE
END OpenTty;

(* TRUE if r reads standard input, for .rd *)
PROCEDURE IsTty*(VAR r: Reader): BOOLEAN;
BEGIN
  RETURN r.tty
END IsTty;

(* TRUE if a and b are at the same place of the same text, or both read
   nothing: the C's comparing of two ips *)
PROCEDURE Same*(VAR a, b: Reader): BOOLEAN;
BEGIN
  RETURN (a.body = b.body) & (a.pos = b.pos) & (a.tty = b.tty)
END Same;

BEGIN
  local := NIL; charOut := NIL; ligature := NIL; trin := NIL;
  eschar := ORD("\");
  minus := -1; acute := -1; grave := -1; under := -1;
  watchlength := 30;
  contab := NewTable(); Grow(contab)
END TroffMacros.
