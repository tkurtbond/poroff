MODULE VgrindDefs;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* VgrindDefs: vfontedpr's language definitions, an entry of the
   vgrindefs file in termcap's form: names separated by "|", then
   fields separated by ":", flags ("oc"), strings ("kw=...") and
   numbers ("li#80"), a field "xx@" cancelling those after it, and a
   last field "tc=name" taking the fields of the entry name.

   Ported from heirloom-doctools' vgrind/vgrindefs.c (tgetent,
   tnchktc, tnamatch, tskip, tgetflag, tgetstr, tdecode; tgetnum,
   which vfontedpr never calls, is not ported), at 2e9b0c6, under its
   licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved.  The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	from OpenSolaris "vgrindefs.c	1.10	92/07/21 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)vgrindefs.c	1.3 (gritter) 10/22/05

	from UCB 5.1 (Berkeley) 6/5/85

   What the C does, which this keeps:
   - An entry is a line, a line ending in a backslash joined to the
     next with the backslash dropped; one beginning with "#" is never
     matched. The first entry with the name among its names is taken,
     the file read again from its start for a tc= entry's, at most 32
     times ("Infinite tc= loop").
   - The last field is found looking back from the entry's third byte
     from its end for a ":", so it is the last field only if the entry
     ends in one; an entry with no ":" there is "Bad vgrind entry". A
     last field beginning "tc" names the entry from its fourth byte to
     the next ":", whatever its third is; that entry's fields, less
     its names, replace it. After either message Get gives 0, as for
     an entry not found.
   - A flag or string is looked for field by field from the second,
     comparing a field's first two bytes, and the byte after the one
     compared is read whether it matched or not: so an empty field
     (two ":"s together) hides the field after it, as in the C.
   - A string's value ends at a ":" the byte before which, in the
     value, isn't a backslash, which is kept ("\:" is a ":" escaped
     for vfontedpr's expressions).

   What poroff does differently (PLAN.md, Phase 16.1, chunk 2):
   - No limits (#3b): the C cuts an entry at 1024 bytes ("Vgrind entry
     too long", the rest of the line read as another entry), a tc=
     name at 15 and a string's value at its caller's buffer.
   - The last entry is read when it has no newline after it (#4b); the
     C never reads it.
   - The C reads before the entry looking for its last ":" in an entry
     of fewer than three bytes or with none, past a tc= name with no
     ":" after it, and before its buffer at a value's first byte to see
     whether it follows a backslash (decision 11): here the search
     stops at the entry's start, the name at its end, and a value's
     first byte follows nothing.

   Ported by meaning: the entry is a String, and the C's pointers into
   it indices. *)

IMPORT S := RoffStrings, RoffInput, RoffDiag, UnixErrors;

CONST
  MaxHop = 32;  (* the C's MAXHOP: tc= indirections, against a loop *)

VAR
  entry: S.String;  (* the entry Get found, 0X-terminated *)
  file: S.String;  (* the vgrindefs file Get reads *)
  hopcount: INTEGER;

(* A message on standard error, with nothing before it, as the C's
   write(2, ...) *)
PROCEDURE Msg(s-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String(s); RoffDiag.Ln; RoffDiag.End
END Msg;

(* Whether name is one of the names of e (tnamatch) *)
PROCEDURE NameMatch(e-, name-: ARRAY OF CHAR): BOOLEAN;
  VAR b, n: LONGINT;
BEGIN
  b := 0;
  IF e[0] = "#" THEN RETURN FALSE END;
  LOOP
    n := 0;
    WHILE (name[n] # 0X) & (e[b] = name[n]) DO INC(b); INC(n) END;
    IF (name[n] = 0X) & ((e[b] = "|") OR (e[b] = ":") OR (e[b] = 0X)) THEN
      RETURN TRUE
    END;
    WHILE (e[b] # 0X) & (e[b] # ":") & (e[b] # "|") DO INC(b) END;
    IF (e[b] = 0X) OR (e[b] = ":") THEN RETURN FALSE END;
    INC(b)
  END
END NameMatch;

(* buf[from .. to-1], 0X-terminated *)
PROCEDURE Part(buf-: ARRAY OF CHAR; from, to: LONGINT): S.String;
  VAR s: S.String; i: LONGINT;
BEGIN
  NEW(s, to - from + 1);
  FOR i := from TO to - 1 DO s[i - from] := buf[i] END;
  s[to - from] := 0X;
  RETURN s
END Part;

PROCEDURE ^ CheckTc(VAR e: S.String): INTEGER;

(* The entry of the file with name among its names, in e (tgetent): 1
   if found, 0 if not, -1 if the file can't be opened *)
PROCEDURE Find(name-: ARRAY OF CHAR; VAR e: S.String): INTEGER;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; buf, b, t: S.String;
    n, i, len, k: LONGINT; c: CHAR;
BEGIN
  IF ~RoffInput.Open(file^, r, err) THEN RETURN -1 END;
  RoffInput.ReadAll(r, buf, n); RoffInput.Close(r);
  NEW(b, 256);
  i := 0;
  WHILE i < n DO
    len := 0;
    LOOP
      IF i = n THEN EXIT END;  (* the last entry, with no newline: #4b *)
      c := buf[i]; INC(i);
      IF c = 0AX THEN
        (* a backslash before the newline joins the next line *)
        IF (len > 0) & (b[len - 1] = "\") THEN DEC(len) ELSE EXIT END
      ELSE
        IF len + 1 >= LEN(b^) THEN
          NEW(t, 2 * LEN(b^));
          FOR k := 0 TO len - 1 DO t[k] := b[k] END;
          b := t
        END;
        b[len] := c; INC(len)
      END
    END;
    b[len] := 0X;
    IF NameMatch(b^, name) THEN
      e := Part(b^, 0, len);
      RETURN CheckTc(e)
    END
  END;
  RETURN 0
END Find;

(* If e's last field is tc=name, puts name's fields in its place
   (tnchktc): 1, or 0 after a message *)
PROCEDURE CheckTc(VAR e: S.String): INTEGER;
  VAR p, q, k, len: LONGINT; tcname, tc, head, tail: S.String;
BEGIN
  len := S.Length(e^);
  k := len - 3;
  WHILE (k >= 0) & (e[k] # ":") DO DEC(k) END;
  IF k < 0 THEN Msg("Bad vgrind entry"); RETURN 0 END;
  p := k + 1;  (* the beginning of the last field *)
  IF (e[p] # "t") OR (e[p + 1] # "c") THEN RETURN 1 END;
  (* the name from the field's fourth byte, if it has one *)
  q := p + 3;
  IF q > len THEN q := len END;
  k := q;
  WHILE (k < len) & (e[k] # ":") DO INC(k) END;
  tcname := Part(e^, q, k);
  INC(hopcount);
  IF hopcount > MaxHop THEN Msg("Infinite tc= loop"); RETURN 0 END;
  IF Find(tcname^, tc) # 1 THEN RETURN 0 END;
  (* its fields, less its names: CheckTc found a ":" in it *)
  q := 0;
  WHILE tc[q] # ":" DO INC(q) END;
  head := Part(e^, 0, p); tail := Part(tc^, q + 1, S.Length(tc^));
  e := S.Concat(head^, tail^);
  RETURN 1
END CheckTc;

(* Finds the entry name in the vgrindefs file path, for Flag and Str
   (tgetent): 1 if found, 0 if not (after "Bad vgrind entry" or
   "Infinite tc= loop" if those were why), -1 if path can't be opened *)
PROCEDURE Get*(path-, name-: ARRAY OF CHAR): INTEGER;
BEGIN
  file := S.New(path); hopcount := 0;
  entry := S.New("");
  RETURN Find(name, entry)
END Get;

(* The index of the next field after i, or of the entry's end (tskip) *)
PROCEDURE Skip(i: LONGINT): LONGINT;
BEGIN
  WHILE (entry[i] # 0X) & (entry[i] # ":") DO INC(i) END;
  IF entry[i] = ":" THEN INC(i) END;
  RETURN i
END Skip;

(* Whether the entry has the flag id, two bytes (tgetflag) *)
PROCEDURE Flag*(id-: ARRAY OF CHAR): BOOLEAN;
  VAR b: LONGINT;
BEGIN
  b := 0;
  LOOP
    b := Skip(b);
    IF entry[b] = 0X THEN RETURN FALSE END;
    (* the C's "*bp++ == id[0] && *bp != 0 && *bp++ == id[1]": each
       byte compared is passed, matched or not *)
    IF entry[b] = id[0] THEN
      INC(b);
      IF entry[b] # 0X THEN
        IF entry[b] = id[1] THEN
          INC(b);
          IF (entry[b] = 0X) OR (entry[b] = ":") THEN RETURN TRUE
          ELSIF entry[b] = "@" THEN RETURN FALSE
          END
        ELSE INC(b)
        END
      END
    ELSE INC(b)
    END
  END
END Flag;

(* The value of the entry's string id, two bytes, or NIL (tgetstr,
   tdecode) *)
PROCEDURE Str*(id-: ARRAY OF CHAR): S.String;
  VAR b, e: LONGINT; v: S.String; prev: CHAR;
BEGIN
  b := 0;
  LOOP
    b := Skip(b);
    IF entry[b] = 0X THEN RETURN NIL END;
    (* "*bp++ != id[0] || *bp == 0 || *bp++ != id[1]": as in Flag *)
    IF entry[b] # id[0] THEN INC(b)
    ELSE
      INC(b);
      IF entry[b] # 0X THEN
        IF entry[b] # id[1] THEN INC(b)
        ELSE
          INC(b);
          IF entry[b] = "@" THEN RETURN NIL
          ELSIF entry[b] = "=" THEN
            INC(b); e := b; prev := 0X;
            WHILE (entry[e] # 0X) & ((entry[e] # ":") OR (prev = "\")) DO
              prev := entry[e]; INC(e)
            END;
            v := Part(entry^, b, e);
            RETURN v
          END
        END
      END
    END
  END
END Str;

BEGIN
  entry := S.New(""); file := S.New(""); hopcount := 0
END VgrindDefs.
