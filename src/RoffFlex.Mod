MODULE RoffFlex;
(* RoffFlex: a table-driven scanner, the one flex 2.6.4 writes as yylex
   in its skeleton (flex.skl) for a scanner with the default (compressed)
   tables, one buffer, `%option noyywrap`, no REJECT, no yymore and no
   unput, driving the tables flex makes of a scanner's rules (PLAN.md,
   Phase 11: the user's #2b of 2026-12-13, for pic's picl.l and later
   grap's grapl.l). Its tables come from a module a tool generates from
   flex's output (PicLexTables, by tools/mkpiclex), and it does what the
   skeleton does in the same order: the longest match, backing up to the
   last accepting state, `^` through the buffer's at-beginning-of-line
   flag, the buffer kept from one call to the next (so what was read
   ahead for one token is scanned for the next, whatever the client did
   in between), and its own Input, which reads from that buffer before
   it asks for more. Flex's licence lets the scanners it writes,
   skeleton included, be used under any terms; this one is poroff's own.
   New code, with no C original: BSD 3-Clause (LICENSE).

   The client extends Scanner, gives it Read (the skeleton's YY_INPUT,
   here one character at a time, as pic's is), and writes yylex as a
   loop over Next: Next scans one token and returns the number of the
   rule matched (1 .. the rules), the rule flex adds to echo what no
   rule matches (the last), or, at the end of the input, EofAction(s),
   having set the token's text (Text, Length) as yytext and yyleng are
   set and done YY_RULE_SETUP's update of the at-beginning-of-line flag.
   The client then runs the rule's action, and either returns from its
   yylex or calls Next again, as the skeleton's YY_BREAK goes on.

   Halts (AGENTS.md, "Halt codes"): 108, a Scanner method the client
   doesn't define. *)

CONST
  BufSize = 16384;  (* YY_BUF_SIZE *)
  EobChar = 0X;  (* YY_END_OF_BUFFER_CHAR *)

  (* a buffer's states, yy_buffer_status *)
  BufferNew = 0; BufferNormal = 1; BufferEofPending = 2;

  (* yy_get_next_buffer's results, EOB_ACT_... *)
  ContinueScan = 0; EndOfFile = 1; LastMatch = 2;

  (* the parts of yylex's scan, its labels *)
  Match = 0; FindAction = 1;

  Unbound = 108;

TYPE
  Table* = POINTER TO ARRAY OF INTEGER;
  Buffer = POINTER TO ARRAY OF CHAR;

  (* flex's tables, named as in its output without the yy_, and the
     numbers its code is written with *)
  Tables* = POINTER TO TablesDesc;
  TablesDesc* = RECORD
    accept*: Table;  (* state to the rule it accepts, or 0 *)
    ec*: Table;  (* character to its equivalence class *)
    meta*: Table;  (* class to its meta-class, for the templates *)
    base*, def*, nxt*, chk*: Table;  (* the compressed transitions *)
    lastDfa*: INTEGER;  (* states from it on are templates: the class
                           becomes its meta-class (`>= 610`) *)
    jamState*: INTEGER;  (* the state with no way out (609) *)
    jamBase*: INTEGER;  (* base of a state the match stops at (900) *)
    endOfBuffer*: INTEGER  (* YY_END_OF_BUFFER, the end-of-buffer
                              action; EofAction(s) follows it *)
  END;

  Scanner* = POINTER TO ScannerDesc;
  ScannerDesc* = RECORD
    t: Tables;
    buf: Buffer;  (* yy_ch_buf, bufSize + 2 long *)
    bufSize: INTEGER;
    nChars: INTEGER;  (* yy_n_chars: the characters in buf *)
    cBufP: INTEGER;  (* yy_c_buf_p: where the scan goes on *)
    textPtr: INTEGER;  (* yytext_ptr *)
    leng: INTEGER;  (* yyleng *)
    holdChar: CHAR;  (* yy_hold_char: what the 0X after yytext hides *)
    start: INTEGER;  (* yy_start: 1 + 2 * the start condition *)
    atBol: BOOLEAN;  (* the buffer's yy_at_bol *)
    status: INTEGER;  (* the buffer's yy_buffer_status *)
    lastAcceptingState, lastAcceptingCpos: INTEGER
  END;

(* Init: makes s a scanner over t's tables, as yylex's first call sets
   up its buffer, in the start condition INITIAL *)
PROCEDURE Init*(s: Scanner; t: Tables);
BEGIN
  s.t := t;
  s.bufSize := BufSize;
  NEW(s.buf, BufSize + 2);
  s.start := 1;
  s.leng := 0;
  s.lastAcceptingState := 0; s.lastAcceptingCpos := 0;
  (* yy_init_buffer's yy_flush_buffer, and yy_load_buffer_state *)
  s.nChars := 0;
  s.buf[0] := EobChar; s.buf[1] := EobChar;
  s.atBol := TRUE;
  s.status := BufferNew;
  s.textPtr := 0; s.cBufP := 0;
  s.holdChar := s.buf[0]
END Init;

(* Read: YY_INPUT for one character: sets ch to the next character of
   the input and returns TRUE, or returns FALSE at its end. A client's
   must never give 0X. *)
PROCEDURE (s: Scanner) Read*(VAR ch: CHAR): BOOLEAN;
BEGIN
  HALT(Unbound)
END Read;

(* Restart: yyrestart: forgets what is in the buffer, and is at the
   beginning of a line. The start condition stays. *)
PROCEDURE Restart*(s: Scanner);
BEGIN
  s.nChars := 0;
  s.buf[0] := EobChar; s.buf[1] := EobChar;
  s.atBol := TRUE;
  s.status := BufferNew;
  s.textPtr := 0; s.cBufP := 0;
  s.holdChar := s.buf[0]
END Restart;

(* Begin: BEGIN cond *)
PROCEDURE Begin*(s: Scanner; cond: INTEGER);
BEGIN
  s.start := 1 + 2 * cond
END Begin;

(* Start: YY_START, the start condition *)
PROCEDURE Start*(s: Scanner): INTEGER;
BEGIN
  RETURN (s.start - 1) DIV 2
END Start;

(* EofAction: YY_STATE_EOF(cond), what Next returns at the end of the
   input in the start condition cond *)
PROCEDURE EofAction*(s: Scanner; cond: INTEGER): INTEGER;
BEGIN
  RETURN s.t.endOfBuffer + cond + 1
END EofAction;

(* Length: yyleng *)
PROCEDURE Length*(s: Scanner): INTEGER;
BEGIN
  RETURN s.leng
END Length;

(* Char: yytext[i], for i in 0 .. Length(s) - 1 *)
PROCEDURE Char*(s: Scanner; i: INTEGER): CHAR;
BEGIN
  ASSERT((i >= 0) & (i < s.leng));
  RETURN s.buf[s.textPtr + i]
END Char;

(* Text: yytext, cut to fit text with a 0X after it *)
PROCEDURE Text*(s: Scanner; VAR text: ARRAY OF CHAR);
VAR i, n: INTEGER;
BEGIN
  n := s.leng;
  IF n > LEN(text) - 1 THEN n := SHORT(LEN(text)) - 1 END;
  FOR i := 0 TO n - 1 DO text[i] := s.buf[s.textPtr + i] END;
  text[n] := 0X
END Text;

(* GetNextBuffer: yy_get_next_buffer: moves the text of the token being
   scanned to the front of the buffer and reads one more character after
   it, unless the input has ended. *)
PROCEDURE GetNextBuffer(s: Scanner): INTEGER;
VAR numberToMove, i, result: INTEGER; ch: CHAR;
  new: Buffer;
BEGIN
  ASSERT(s.cBufP <= s.nChars + 1);  (* "end of buffer missed" *)
  numberToMove := s.cBufP - s.textPtr - 1;
  FOR i := 0 TO numberToMove - 1 DO
    s.buf[i] := s.buf[s.textPtr + i]
  END;
  IF s.status = BufferEofPending THEN
    (* don't read: Read need not give the end again *)
    s.nChars := 0
  ELSE
    IF s.bufSize - numberToMove - 1 <= 0 THEN
      (* no room: twice as big, as the skeleton grows its own buffer *)
      NEW(new, 2 * s.bufSize + 2);
      FOR i := 0 TO s.bufSize + 1 DO new[i] := s.buf[i] END;
      s.buf := new; s.bufSize := 2 * s.bufSize
    END;
    IF s.Read(ch) THEN
      ASSERT(ch # 0X);
      s.buf[numberToMove] := ch; s.nChars := 1
    ELSE
      s.nChars := 0
    END
  END;
  IF s.nChars = 0 THEN
    IF numberToMove = 0 THEN
      result := EndOfFile;
      Restart(s)
    ELSE
      result := LastMatch;
      s.status := BufferEofPending
    END
  ELSE
    result := ContinueScan
  END;
  INC(s.nChars, numberToMove);
  s.buf[s.nChars] := EobChar;
  s.buf[s.nChars + 1] := EobChar;
  s.textPtr := 0;
  RETURN result
END GetNextBuffer;

(* Step: one transition of the automaton from state on class c *)
PROCEDURE Step(t: Tables; state, c: INTEGER): INTEGER;
BEGIN
  WHILE t.chk[t.base[state] + c] # state DO
    state := t.def[state];
    IF state >= t.lastDfa THEN c := t.meta[c] END
  END;
  RETURN t.nxt[t.base[state] + c]
END Step;

(* Class: the equivalence class of the character at i, a 0X being
   class 1, as yy_get_previous_state takes it *)
PROCEDURE Class(s: Scanner; i: INTEGER): INTEGER;
BEGIN
  IF s.buf[i] = 0X THEN RETURN 1 END;
  RETURN s.t.ec[ORD(s.buf[i])]
END Class;

(* GetPreviousState: yy_get_previous_state: the state the automaton is
   in once it has read the token's text so far again *)
PROCEDURE GetPreviousState(s: Scanner): INTEGER;
VAR state, cp: INTEGER;
BEGIN
  state := s.start;
  IF s.atBol THEN INC(state) END;
  FOR cp := s.textPtr TO s.cBufP - 1 DO
    IF s.t.accept[state] # 0 THEN
      s.lastAcceptingState := state;
      s.lastAcceptingCpos := cp
    END;
    state := Step(s.t, state, Class(s, cp))
  END;
  RETURN state
END GetPreviousState;

(* TryNulTrans: yy_try_NUL_trans: the state after a 0X read as text, or
   0 if the automaton jams on it *)
PROCEDURE TryNulTrans(s: Scanner; state: INTEGER): INTEGER;
BEGIN
  IF s.t.accept[state] # 0 THEN
    s.lastAcceptingState := state;
    s.lastAcceptingCpos := s.cBufP
  END;
  state := Step(s.t, state, 1);
  IF state = s.t.jamState THEN RETURN 0 END;
  RETURN state
END TryNulTrans;

(* Next: scans the next token, as the body of yylex's loop does up to
   its action switch, and returns the action to run: a rule's number,
   or EofAction(s, Start(s)) at the end of the input. The end-of-buffer
   action, which reads more input, is run here. *)
PROCEDURE Next*(s: Scanner): INTEGER;
VAR t: Tables; state, cp, bp, act, matched, next, part: INTEGER;
BEGIN
  t := s.t;
  cp := s.cBufP;
  s.buf[cp] := s.holdChar;  (* support of yytext *)
  bp := cp;
  state := s.start;
  IF s.atBol THEN INC(state) END;
  part := Match;
  LOOP
    IF part = Match THEN
      REPEAT
        IF t.accept[state] # 0 THEN
          s.lastAcceptingState := state;
          s.lastAcceptingCpos := cp
        END;
        state := Step(t, state, t.ec[ORD(s.buf[cp])]);
        INC(cp)
      UNTIL t.base[state] = t.jamBase;
      part := FindAction
    END;
    IF part = FindAction THEN
      act := t.accept[state];
      IF act = 0 THEN  (* back up *)
        cp := s.lastAcceptingCpos;
        state := s.lastAcceptingState;
        act := t.accept[state]
      END;
      (* YY_DO_BEFORE_ACTION *)
      s.textPtr := bp;
      s.leng := cp - bp;
      s.holdChar := s.buf[cp];
      s.buf[cp] := 0X;
      s.cBufP := cp
    END;
    (* do_action: of the actions, only the end-of-buffer one is the
       skeleton's *)
    IF act # t.endOfBuffer THEN EXIT END;
    matched := cp - s.textPtr - 1;
    s.buf[cp] := s.holdChar;
    IF s.status = BufferNew THEN s.status := BufferNormal END;
    IF s.cBufP <= s.nChars THEN
      (* a 0X in the text, not the end of the buffer *)
      s.cBufP := s.textPtr + matched;
      state := GetPreviousState(s);
      next := TryNulTrans(s, state);
      bp := s.textPtr;
      IF next # 0 THEN
        INC(s.cBufP); cp := s.cBufP;
        state := next;
        part := Match
      ELSE
        cp := s.cBufP;
        part := FindAction
      END
    ELSE
      CASE GetNextBuffer(s) OF
      | EndOfFile:
        (* yywrap is 1 under noyywrap: the end of the input *)
        s.cBufP := s.textPtr;
        act := EofAction(s, Start(s));
        EXIT
      | ContinueScan:
        s.cBufP := s.textPtr + matched;
        state := GetPreviousState(s);
        cp := s.cBufP;
        bp := s.textPtr;
        part := Match
      | LastMatch:
        s.cBufP := s.nChars;
        state := GetPreviousState(s);
        cp := s.cBufP;
        bp := s.textPtr;
        part := FindAction
      END
    END
  END;
  IF act < t.endOfBuffer THEN
    (* YY_RULE_SETUP's YY_USER_ACTION-less part: ^ *)
    IF s.leng > 0 THEN
      s.atBol := s.buf[s.textPtr + s.leng - 1] = 0AX
    END
  END;
  RETURN act
END Next;

(* Buffered: TRUE if the buffer holds characters read ahead of the
   last match, which Input gives before it asks Read for more *)
PROCEDURE Buffered*(s: Scanner): BOOLEAN;
BEGIN
  RETURN s.cBufP < s.nChars
END Buffered;

(* Input: flex's input(): the next character, from what the buffer
   holds after the token before it asks Read for more, or 0X at the end
   of the input. yytext stays as it was. *)
PROCEDURE Input*(s: Scanner): CHAR;
VAR c: CHAR; offset: INTEGER;
BEGIN
  s.buf[s.cBufP] := s.holdChar;
  IF (s.buf[s.cBufP] = EobChar) & (s.cBufP >= s.nChars) THEN
    (* need more input *)
    offset := s.cBufP - s.textPtr;
    INC(s.cBufP);
    CASE GetNextBuffer(s) OF
    | LastMatch:
      (* no token to match: the end of the input *)
      Restart(s);
      RETURN 0X
    | EndOfFile:
      RETURN 0X
    | ContinueScan:
      s.cBufP := s.textPtr + offset
    END
  END;
  c := s.buf[s.cBufP];
  s.buf[s.cBufP] := 0X;  (* preserve yytext *)
  INC(s.cBufP);
  s.holdChar := s.buf[s.cBufP];
  s.atBol := c = 0AX;
  RETURN c
END Input;

END RoffFlex.
