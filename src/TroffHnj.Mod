MODULE TroffHnj;
(* LibHnj is dual licensed under LGPL and MPL. Boilerplate for both
 * licenses follows.
 *)

(* LibHnj - a library for high quality hyphenation and justification
 * Copyright (C) 1998 Raph Levien,
 * 	     (C) 2001 ALTLinux, Moscow (http://www.alt-linux.org),
 *           (C) 2001 Peter Novodvorsky (nidd@cs.msu.su)
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Library General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Library General Public License for more details.
 *
 * You should have received a copy of the GNU Library General Public
 * License along with this library; if not, write to the
 * Free Software Foundation, Inc., 59 Temple Place - Suite 330,
 * Boston, MA  02111-1307  USA.
 *)

(*
 * The contents of this file are subject to the Mozilla Public License
 * Version 1.0 (the "MPL"); you may not use this file except in
 * compliance with the MPL.  You may obtain a copy of the MPL at
 * http://www.mozilla.org/MPL/
 *
 * Software distributed under the MPL is distributed on an "AS IS" basis,
 * WITHOUT WARRANTY OF ANY KIND, either express or implied. See the MPL
 * for the specific language governing rights and limitations under the
 * MPL.
 *
 *)

(*
 * Changes by Gunnar Ritter, Freiburg i. Br., Germany, August 2005.
 *
 * Sccsid @(#)hyphen.c	1.5 (gritter) 4/19/06
 *)

(*
 * Translated from C to Oberon-2 for poroff, in December 2026, from the
 * Heirloom Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffHnj: Liang's hyphenation by patterns, the dictionaries .hylang
   loads (data/hyphen/hyph_*.dic). From heirloom-doctools'
   troff/libhnj/hyphen.c (hnj_hyphen_load, hnj_hyphen_hyphenate, and
   the hash table and states they build with), LGPL 2.1 or later
   (LICENSE.d/COPYING.LGPL), or MPL 1.0, as this module is; poroff
   takes it under the LGPL (LICENSE).

   A dictionary's first line names its character set, which troff
   ignores (every upstream dictionary says UTF-8: the patterns and the
   words are bytes). After it, each line is a pattern, or a comment if
   it begins with "%". A pattern is letters with digits between them:
   "1ba" says a break before "ba" is odd, so allowed, at level 1; "."
   stands for a word's end. The patterns are kept as a finite-state
   machine, a trie of their letters whose states fall back, when a
   letter has no transition, to the state of the longest proper suffix
   that is one; a state that ends a pattern holds its digits (match).
   A word is run through it with "." on either side, and each pattern
   found raises the levels it covers; an odd level is a break.

   Differences from the C (docs/user/differences.md):
   - Lines are read whole (Phase 8.1, #1b). The C reads them into 80
     bytes (the first line into 20), so a longer one is read as two or
     more, which make wrong patterns; and a 79-byte one wrote a byte
     past its pattern buffer (decision 11).
   - Every pattern on a line is read (#2b), separated by bytes up to
     " " (the C's separators), as TeX's \patterns and groff's .hpf do;
     the C reads the first. A word beginning with "%" ends the line, as
     a comment: where the C would have read it (after blanks at the
     line's start), the C's pattern was empty, which does nothing.
   - A pattern whose digit comes before a leading "." ("1.ab") wrote a
     byte before the hyphens' array; this drops that digit (decision
     11). No upstream dictionary has one.

   None of the three changes what upstream's dictionaries give (Phase
   8.1: none has a line longer than 76 bytes, nor two words on a line,
   nor such a pattern). *)

IMPORT RoffInput, RoffStrings, UnixErrors, TroffEnv;

CONST
  HashSize = 31627;  (* as the C's HASH_SIZE *)
  Zero = "0";

TYPE
  String = RoffStrings.String;
  Chars = POINTER TO ARRAY OF CHAR;
  Ints = POINTER TO ARRAY OF LONGINT;

  (* a state: the digits of the pattern it ends, if any (the C's
     match, its leading zeros left out), the state to fall back to
     (-1 for none), and its transitions, each a letter and a state *)
  State = RECORD
    match: String;
    fallback: LONGINT;
    ntrans: LONGINT;
    ch: Chars;
    to: Ints
  END;
  States = POINTER TO ARRAY OF State;

  Dict* = POINTER TO DictDesc;
  DictDesc* = RECORD (TroffEnv.DictDesc)
    states: States;
    nstates: LONGINT
  END;

  (* the hash table of the states' strings, used while loading *)
  Entry = POINTER TO EntryDesc;
  EntryDesc = RECORD
    next: Entry;
    key: String;
    val: LONGINT
  END;
  Table = POINTER TO ARRAY HashSize OF Entry;

(* the C's hnj_string_hash, any hash serving as well: nothing depends on
   the table's order *)
PROCEDURE Hash(key-: ARRAY OF CHAR; from: LONGINT): LONGINT;
  VAR h, i: LONGINT;
BEGIN
  h := 0; i := from;
  WHILE key[i] # 0X DO
    h := (h * 31 + ORD(key[i])) MOD HashSize; INC(i)
  END;
  RETURN h
END Hash;

(* whether a, a string, is b's from b[from] on *)
PROCEDURE Same(a-, b-: ARRAY OF CHAR; from: LONGINT): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (a[i] # 0X) & (a[i] = b[from + i]) DO INC(i) END;
  RETURN a[i] = b[from + i]
END Same;

(* the state of key[from ..], or -1 *)
PROCEDURE LookupFrom(t: Table; key-: ARRAY OF CHAR; from: LONGINT): LONGINT;
  VAR e: Entry;
BEGIN
  e := t[Hash(key, from)];
  WHILE (e # NIL) & ~Same(e.key^, key, from) DO e := e.next END;
  IF e = NIL THEN RETURN -1 END;
  RETURN e.val
END LookupFrom;

(* the state of key, or -1 *)
PROCEDURE Lookup(t: Table; key-: ARRAY OF CHAR): LONGINT;
BEGIN
  RETURN LookupFrom(t, key, 0)
END Lookup;

PROCEDURE Insert(t: Table; key-: ARRAY OF CHAR; val: LONGINT);
  VAR e: Entry; h: LONGINT;
BEGIN
  h := Hash(key, 0);
  NEW(e); e.key := RoffStrings.New(key); e.val := val;
  e.next := t[h]; t[h] := e
END Insert;

(* the state of key, made if it isn't there (hnj_get_state) *)
PROCEDURE GetState(d: Dict; t: Table; key-: ARRAY OF CHAR): LONGINT;
  VAR n, i: LONGINT; s: States;
BEGIN
  n := Lookup(t, key);
  IF n >= 0 THEN RETURN n END;
  n := d.nstates;
  Insert(t, key, n);
  IF n >= LEN(d.states^) THEN
    NEW(s, 2 * LEN(d.states^));
    FOR i := 0 TO n - 1 DO s[i] := d.states[i] END;
    d.states := s
  END;
  d.states[n].match := NIL; d.states[n].fallback := -1;
  d.states[n].ntrans := 0; d.states[n].ch := NIL; d.states[n].to := NIL;
  INC(d.nstates);
  RETURN n
END GetState;

(* a transition from state from to state to by ch, which from hasn't
   (hnj_add_trans) *)
PROCEDURE AddTrans(d: Dict; from, to: LONGINT; ch: CHAR);
  VAR n, i: LONGINT; c: Chars; s: Ints;
BEGIN
  n := d.states[from].ntrans;
  IF n = 0 THEN
    NEW(d.states[from].ch, 4); NEW(d.states[from].to, 4)
  ELSIF n = LEN(d.states[from].ch^) THEN
    NEW(c, 2 * n); NEW(s, 2 * n);
    FOR i := 0 TO n - 1 DO
      c[i] := d.states[from].ch[i]; s[i] := d.states[from].to[i]
    END;
    d.states[from].ch := c; d.states[from].to := s
  END;
  d.states[from].ch[n] := ch; d.states[from].to[n] := to;
  d.states[from].ntrans := n + 1
END AddTrans;

(* The pattern line[start .. end-1], its letters and digits, into the
   machine (the body of hnj_hyphen_load's loop) *)
PROCEDURE AddPattern(d: Dict; t: Table; line-: ARRAY OF CHAR;
    start, end: LONGINT);
  VAR word, pattern: Chars; i, j, n, last, found: LONGINT; ch: CHAR;
BEGIN
  NEW(word, end - start + 1); NEW(pattern, end - start + 2);
  j := 0; pattern[0] := Zero;
  FOR i := start TO end - 1 DO
    ch := line[i];
    IF (ch >= "0") & (ch <= "9") THEN
      pattern[j] := ch
    ELSE
      word[j] := ch; INC(j); pattern[j] := Zero
    END
  END;
  word[j] := 0X; pattern[j + 1] := 0X;
  (* leading zeros are left out of the match *)
  i := 0; WHILE pattern[i] = Zero DO INC(i) END;
  found := Lookup(t, word^);
  n := GetState(d, t, word^);
  d.states[n].match := RoffStrings.Sub(pattern^, i, j + 1 - i);
  (* the transitions to it from each prefix not already a state, and
     from the longest that is *)
  WHILE found < 0 DO
    last := n;
    ch := word[j - 1]; word[j - 1] := 0X; DEC(j);
    found := Lookup(t, word^);
    n := GetState(d, t, word^);
    AddTrans(d, n, last, ch)
  END
END AddPattern;

PROCEDURE Separator(ch: CHAR): BOOLEAN;
BEGIN
  RETURN ch <= " "
END Separator;

(* The dictionary in the file path (hnj_hyphen_load), or NIL if it
   can't be opened or is a directory. A read error ends it, as the C's
   fgets does. The C took a directory, where it opens, for an empty
   dictionary (Linux) or read its bytes (NetBSD); here it is refused
   on every system, as groff refuses it (the user's choice, Phase 8.1,
   chunk 2, #1b, 2026-12-11). *)
PROCEDURE Load*(path-: ARRAY OF CHAR): Dict;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; d: Dict; t: Table;
    line: String; len, i, start, h: LONGINT; e: Entry; s: LONGINT;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN NIL END;
  IF RoffInput.IsDirectory(r) THEN RoffInput.Close(r); RETURN NIL END;
  NEW(t); FOR i := 0 TO HashSize - 1 DO t[i] := NIL END;
  Insert(t, "", 0);
  NEW(d); NEW(d.states, 1024); d.nstates := 1;
  d.states[0].match := NIL; d.states[0].fallback := -1;
  d.states[0].ntrans := 0; d.states[0].ch := NIL; d.states[0].to := NIL;
  line := NIL;
  (* the character set's line, ignored *)
  IF RoffInput.ReadLine(r, line, len) THEN
    WHILE RoffInput.ReadLine(r, line, len) DO
      IF line[0] # "%" THEN
        i := 0;
        LOOP
          WHILE (i < len) & Separator(line[i]) DO INC(i) END;
          IF (i = len) OR (line[i] = "%") THEN EXIT END;
          start := i;
          WHILE (i < len) & ~Separator(line[i]) DO INC(i) END;
          AddPattern(d, t, line^, start, i)
        END
      END
    END
  END;
  RoffInput.Close(r);
  (* each state's fallback: its longest proper suffix that is a state;
     the empty string's state has none *)
  FOR h := 0 TO HashSize - 1 DO
    e := t[h];
    WHILE e # NIL DO
      IF e.val # 0 THEN
        i := 0;
        REPEAT
          INC(i); s := LookupFrom(t, e.key^, i)
        UNTIL s >= 0;
        d.states[e.val].fallback := s
      END;
      e := e.next
    END
  END;
  RETURN d
END Load;

(* The levels of the breaks in word[0 .. size-1], bytes, into
   hyphens[0 .. size-1], digits, with a 0X at hyphens[size]
   (hnj_hyphen_hyphenate): hyphens[i] is the level of a break after
   word[i]; there is none after the first byte, nor in the last two. *)
PROCEDURE Hyphenate*(d: Dict; word-: ARRAY OF CHAR; size: LONGINT;
    VAR hyphens: ARRAY OF CHAR);
  VAR prep, h: Chars; i, j, k, state, offset: LONGINT; ch: CHAR;
    st: State; found: BOOLEAN; match: String;
BEGIN
  (* h[p] is the level of a break after prep[p], word[p-1] *)
  NEW(prep, size + 3); NEW(h, size + 2);
  j := 0; prep[j] := "."; INC(j);
  FOR i := 0 TO size - 1 DO prep[j] := word[i]; INC(j) END;
  FOR i := 0 TO j - 1 DO h[i] := Zero END;
  prep[j] := "."; INC(j); prep[j] := 0X;
  state := 0;
  FOR i := 0 TO j - 1 DO
    ch := prep[i];
    found := FALSE;
    LOOP
      IF state = -1 THEN
        (* no state has the letter: the next begins at the start *)
        state := 0; EXIT
      END;
      st := d.states[state];
      k := 0; WHILE (k < st.ntrans) & (st.ch[k] # ch) DO INC(k) END;
      IF k < st.ntrans THEN
        state := st.to[k]; found := TRUE; EXIT
      END;
      state := st.fallback
    END;
    IF found THEN
      match := d.states[state].match;
      IF match # NIL THEN
        offset := i + 1 - RoffStrings.Length(match^);
        k := 0;
        WHILE match[k] # 0X DO
          (* offset + k is -1 for a digit before a leading ".", which
             the C wrote before its array (decision 11) *)
          IF (offset + k >= 0) & (offset + k < size)
              & (h[offset + k] < match[k]) THEN
            h[offset + k] := match[k]
          END;
          INC(k)
        END
      END
    END
  END;
  (* each level moved to the byte before it, as the C does *)
  i := 0;
  WHILE i < j - 4 DO h[i] := h[i + 1]; INC(i) END;
  h[0] := Zero;
  WHILE i < size DO h[i] := Zero; INC(i) END;
  FOR i := 0 TO size - 1 DO hyphens[i] := h[i] END;
  hyphens[size] := 0X
END Hyphenate;

END TroffHnj.
