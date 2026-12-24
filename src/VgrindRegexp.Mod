MODULE VgrindRegexp;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* VgrindRegexp: vfontedpr's "irregular expressions", the patterns of a
   vgrindefs entry that find a language's comments, strings, blocks and
   procedures: text, "\a" (anything, the least that lets the rest
   match), "\d" (spaces and tabs, or the line's start or end), "\p" (an
   identifier, kept as the procedure's name), "\e" (fails after an
   unescaped escape), "^", "$", "?" (the last part optional), "|"
   (alternation) and "(" ")" (grouping).

   Ported from heirloom-doctools' vgrind/regexp.c (convexp, expconv,
   expmatch, STRNCMP), at 2e9b0c6, under its licence, the Regents of
   the University of California's (LICENSE.d/BERKELEY.LICENSE). Its
   header:

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved.  The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	from OpenSolaris "regexp.c	1.11	92/07/21 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)regexp.c	1.3 (gritter) 10/22/05

	from UCB 5.1 (Berkeley) 6/5/85

   The converted form is the C's, in an array of integers where the C
   has bytes: a block is a descriptor (OPT, STR, META, ALT, OPER bits)
   then, for a string, its length and its bytes; for a metasymbol, its
   letter; for an operation ("|" or "("), its letter and an offset to
   the block it jumps to. Every expression begins with an optional
   "\a", so it matches anywhere in the line, and the position Match
   gives is just after what matched.

   What the C does, which this keeps: a ")" ends the expression, even
   one with no "(" before it, the rest unread; "?" after a string marks
   the whole string optional, and text after it is added to it; "\a"
   and "\p" toggle Escaped at each backslash they pass; a "|" after a
   "|" makes no link back to it.

   What poroff does differently (decision 11): the C keeps a string's
   length and an operation's offset in a signed byte, so a string of
   more than 127 bytes, or a jump over more than 127, goes wild; here
   they are integers. A "|" with nothing before it marks no block
   alternative (the C writes through a null pointer); a "\" at the
   expression's end is dropped (the C copies the 0X and reads past it);
   "$" at the line's end, where it has no newline, matches without
   moving past the end (the C's next match reads past it).

   Ported by meaning: positions in the line are indices, NIL is -1,
   and the line's start, the C's Start, is index 0. *)

IMPORT S := RoffStrings;

CONST
  (* the descriptor's bits *)
  Opt = 1; Str = 2; Meta = 4; Alt = 8; Oper = 16;
  Nil* = -1;

TYPE
  Expr* = POINTER TO ARRAY OF INTEGER;

VAR
  onecase*: BOOLEAN;  (* upper and lower case the same (oc) *)
  idchars*: S.String;  (* identifiers' bytes besides letters and digits *)
  escaped*: BOOLEAN;  (* the last byte \a or \p passed was an escape *)

  (* Convert's state, the C's ure and ccre *)
  re: S.String;
  ure: LONGINT;
  cre: Expr;
  ccre: LONGINT;

  line: S.String;  (* Match's line *)

(* Whether c may be in an identifier (isidchr): an ASCII letter or
   digit, as isalnum is in C.UTF-8, or one of idchars *)
PROCEDURE IsIdChar*(c: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF (c >= "a") & (c <= "z") OR (c >= "A") & (c <= "Z")
      OR (c >= "0") & (c <= "9") THEN
    RETURN TRUE
  END;
  IF c = 0X THEN RETURN FALSE END;
  i := 0;
  WHILE (idchars[i] # 0X) & (idchars[i] # c) DO INC(i) END;
  RETURN idchars[i] = c
END IsIdChar;

(* c in lower case, if onecase (makelower) *)
PROCEDURE Lower*(c: CHAR): CHAR;
BEGIN
  IF onecase & (c >= "A") & (c <= "Z") THEN
    RETURN CHR(ORD(c) - ORD("A") + ORD("a"))
  END;
  RETURN c
END Lower;

(* Points each "|" of the chain ending at acs to ccre, the end of the
   alternation, and acs to Nil *)
PROCEDURE CloseAlt(VAR acs: LONGINT);
  VAR temp: LONGINT;
BEGIN
  REPEAT
    temp := cre[acs + 2];
    cre[acs + 2] := SHORT(ccre - acs);
    acs := acs - temp
  UNTIL temp = 0;
  acs := Nil
END CloseAlt;

(* Converts re from ure to its end or to a ")" (expconv) *)
PROCEDURE Conv;
  VAR cs, acs: LONGINT; c: CHAR;

  PROCEDURE AddChar(c: CHAR);
  BEGIN
    IF (cs = Nil) OR (cre[cs] DIV Str MOD 2 = 0) THEN
      cs := ccre; cre[cs] := Str; cre[cs + 1] := 1; ccre := cs + 2
    ELSE
      INC(cre[cs + 1])
    END;
    cre[ccre] := ORD(c); INC(ccre)
  END AddChar;

  PROCEDURE AddMeta(c: CHAR);
  BEGIN
    cs := ccre; cre[cs] := Meta; cre[cs + 1] := ORD(c); ccre := cs + 2
  END AddMeta;

BEGIN
  acs := Nil; cs := Nil;
  WHILE re[ure] # 0X DO
    c := re[ure]; INC(ure);
    CASE c OF
    | "\":
      c := re[ure];
      IF c = 0X THEN (* dropped: decision 11 *)
      ELSE
        INC(ure);
        IF (c = "a") OR (c = "d") OR (c = "e") OR (c = "p") THEN
          IF (acs # Nil) & (acs # cs) THEN CloseAlt(acs) END;
          AddMeta(c)
        ELSE
          AddChar(c)
        END
      END
    | "^", "$":
      IF (acs # Nil) & (acs # cs) THEN CloseAlt(acs) END;
      AddMeta(c)
    | "?":
      IF (cs # Nil) & ~ODD(cre[cs]) THEN INC(cre[cs]) END
    | "(":
      IF (acs # Nil) & (acs # cs) THEN CloseAlt(acs) END;
      cs := ccre; cre[cs] := Oper; cre[cs + 1] := ORD("("); ccre := cs + 3;
      Conv;
      cre[cs + 2] := SHORT(ccre - cs)
    | ")":
      IF acs # Nil THEN CloseAlt(acs) END;
      AddMeta(c);
      RETURN
    | "|":
      (* a link back to the "|" before, if there is one: 0 ends the
         chain CloseAlt walks *)
      IF (acs # Nil) & (acs # cs) THEN cre[ccre + 2] := SHORT(ccre - acs)
      ELSE cre[ccre + 2] := 0
      END;
      IF (cs # Nil) & (cre[cs] DIV Alt MOD 2 = 0) THEN
        cre[cs] := cre[cs] + Alt
      END;
      cs := ccre; cre[cs] := Oper; cre[cs + 1] := ORD("|"); ccre := cs + 3;
      acs := cs
    ELSE
      AddChar(c)
    END
  END;
  IF acs # Nil THEN CloseAlt(acs) END
END Conv;

(* re converted, or NIL for NIL or an empty one (convexp) *)
PROCEDURE Convert*(expr: S.String): Expr;
  VAR e: Expr;
BEGIN
  IF (expr = NIL) OR (expr[0] = 0X) THEN RETURN NIL END;
  NEW(e, 4 * S.Length(expr^) + 3);
  cre := e; re := expr; ure := 0;
  cre[0] := Meta + Opt; cre[1] := ORD("a"); ccre := 2;
  Conv;
  cre[ccre] := 0;
  cre := NIL; re := NIL;
  RETURN e
END Convert;

(* Whether line[s ..] begins with the n bytes of e from i, line's in
   lower case if onecase (STRNCMP) *)
PROCEDURE Same(s: LONGINT; e: Expr; i, n: LONGINT): BOOLEAN;
BEGIN
  (* e's bytes are never 0X, so a mismatch stops at the line's end *)
  WHILE (n > 0) & (ORD(Lower(line[s])) = e[i]) DO INC(s); INC(i); DEC(n) END;
  RETURN n = 0
END Same;

(* The C's expmatch from block cs of e *)
PROCEDURE Match0(s: LONGINT; e: Expr; cs: LONGINT; VAR m: S.String): LONGINT;
  VAR matched: BOOLEAN; ptr, s1, k: LONGINT; d: INTEGER; c: CHAR;
BEGIN
  matched := FALSE;
  WHILE e[cs] # 0 DO
    d := e[cs];
    IF d DIV Str MOD 2 = 1 THEN
      matched := Same(s, e, cs + 2, e[cs + 1]);
      IF matched THEN INC(s, e[cs + 1]); cs := cs + 2 + e[cs + 1]
      ELSIF d DIV Alt MOD 2 = 1 THEN cs := cs + 2 + e[cs + 1]
      ELSIF d MOD 2 = Opt THEN cs := cs + 2 + e[cs + 1]; matched := TRUE
      ELSE RETURN Nil
      END
    ELSIF d DIV Oper MOD 2 = 1 THEN
      IF e[cs + 1] = ORD("|") THEN
        IF matched THEN cs := cs + e[cs + 2] ELSE cs := cs + 3 END
      ELSE (* "(" *)
        ptr := Match0(s, e, cs + 3, m);
        IF ptr # Nil THEN matched := TRUE; s := ptr
        ELSIF d DIV Alt MOD 2 = 1 THEN matched := FALSE
        ELSIF d MOD 2 = Opt THEN matched := TRUE
        ELSE RETURN Nil
        END;
        cs := cs + e[cs + 2]
      END
    ELSE (* Meta *)
      c := CHR(e[cs + 1]);
      CASE c OF
      | "p", "a":
        (* the rest matched from each place after s in turn *)
        s1 := s;
        LOOP
          ptr := Match0(s1, e, cs + 2, m);
          IF (ptr # Nil) & (s1 # s) THEN
            IF c = "p" THEN
              NEW(m, s1 - s + 1);
              FOR k := s TO s1 - 1 DO m[k - s] := line[k] END;
              m[s1 - s] := 0X
            END;
            RETURN ptr
          ELSIF (ptr # Nil) & (d MOD 2 = Opt) THEN RETURN ptr
          ELSIF ptr # Nil THEN RETURN Nil
          END;
          IF (c = "p") & ~IsIdChar(line[s1]) THEN RETURN Nil END;
          escaped := (line[s1] = "\") & ~escaped;
          IF line[s1] = 0X THEN EXIT END;
          INC(s1)
        END;
        RETURN Nil
      | "e":
        IF escaped THEN RETURN Nil END;
        cs := cs + 2
      | "d":
        ptr := s;
        WHILE (line[s] = " ") OR (line[s] = 9X) DO INC(s) END;
        IF (s # ptr) OR (s = 0) OR (line[s] = 0AX) OR (line[s] = 0X) THEN
          matched := TRUE
        ELSIF d DIV Alt MOD 2 = 1 THEN matched := FALSE
        ELSIF d MOD 2 = Opt THEN matched := TRUE
        ELSE RETURN Nil
        END;
        cs := cs + 2
      | "$":
        IF line[s] = 0AX THEN INC(s); matched := TRUE
        ELSIF line[s] = 0X THEN matched := TRUE  (* not past it: decision 11 *)
        ELSIF d DIV Alt MOD 2 = 1 THEN matched := FALSE
        ELSIF d MOD 2 = Opt THEN matched := TRUE
        ELSE RETURN Nil
        END;
        cs := cs + 2
      | "^":
        IF s = 0 THEN matched := TRUE
        ELSIF d DIV Alt MOD 2 = 1 THEN matched := FALSE
        ELSIF d MOD 2 = Opt THEN matched := TRUE
        ELSE RETURN Nil
        END;
        cs := cs + 2
      | ")":
        RETURN s
      END
    END
  END;
  RETURN s
END Match0;

(* Where e's match in l from s ends, or Nil, with what "\p" matched in
   m if it matched something (expmatch); Nil for a NIL e. l ends in a
   0X; index 0 is its start, for "^" and "\d". *)
PROCEDURE Match*(l: S.String; s: LONGINT; e: Expr; VAR m: S.String): LONGINT;
BEGIN
  IF e = NIL THEN RETURN Nil END;
  line := l;
  RETURN Match0(s, e, 0, m)
END Match;

BEGIN
  onecase := FALSE; escaped := FALSE; idchars := S.New("_")
END VgrindRegexp.
