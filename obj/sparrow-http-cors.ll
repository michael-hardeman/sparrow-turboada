; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare i32 @memcmp (ptr, ptr, i64)
declare void @exit (i32)
declare ptr @malloc (i64)
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
; RM 13.2: what a collection no length clause bounds may hold -- a
; sixty-fourth of the memory the machine says it has, so sixty-four
; such collections fit it, or 256 MiB where the machine will not say
define linkonce_odr i64 @__ada_collection_default_bytes() nounwind noinline cold {
entry:
  %pages = call i64 @sysconf(i32 85)  ; _SC_PHYS_PAGES
  %page = call i64 @sysconf(i32 30)  ; _SC_PAGESIZE
  %counted = icmp sgt i64 %pages, 0
  %sized = icmp sgt i64 %page, 0
  %told = and i1 %counted, %sized
  %product = mul i64 %pages, %page
  %total = select i1 %told, i64 %product, i64 0
  %known = icmp sgt i64 %total, 0
  %share = sdiv i64 %total, 64
  %default = select i1 %known, i64 %share, i64 268435456
  ret i64 %default
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
; ---- What a collection may hold (RM 11.1, RM 13.2) ----
; the reservation is what the collection may hold: what its length
; clause states, or the machine's default, settled on the first ask.
; A stated -1 less what is taken is a number no collection reaches
define linkonce_odr i64 @__ada_collection_spare(ptr %pool) nounwind {
entry:
  %reservation = getelementptr inbounds i8, ptr %pool, i64 560
  %stated = load i64, ptr %reservation
  %unset = icmp eq i64 %stated, 0
  br i1 %unset, label %settle, label %measure
settle:
  %default = call i64 @__ada_collection_default_bytes()
  store i64 %default, ptr %reservation
  br label %measure
measure:
  %bound = phi i64 [ %stated, %entry ], [ %default, %settle ]
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %spare = sub i64 %bound, %taken
  ret i64 %spare
}

define linkonce_odr void @__ada_collection_adjust(ptr %pool, i64 %delta) nounwind {
entry:
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %after = add i64 %taken, %delta
  store i64 %after, ptr %held
  ret void
}

; ---- Collection pools (RM 4.8): size classes, a chain of chunks ----
@__ada_tasks_started = linkonce_odr global i8 0
; every byte a pool holds stays reachable from the chunk chain, so a
; pool that grows is a pool that is being used, never one that leaks --
; and the chunk is the only granularity the collection is counted at,
; which is why the count can afford to ask the machine how large it is
define linkonce_odr ptr @__ada_pool_extend(ptr %pool, i64 %block) nounwind {
entry:
  %least = add i64 %block, 16
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %short = icmp ult i64 %spare, %least
  br i1 %short, label %none, label %room
room:
  %plan = getelementptr inbounds i8, ptr %pool, i64 536
  %planned = load i64, ptr %plan
  %fresh = icmp eq i64 %planned, 0
  %seeded = select i1 %fresh, i64 4096, i64 %planned
  %over = icmp ugt i64 %seeded, 1048576
  %capped = select i1 %over, i64 1048576, i64 %seeded
  %tight = icmp ult i64 %capped, %least
  %sized = select i1 %tight, i64 %least, i64 %capped
  %greedy = icmp ugt i64 %sized, %spare
  %wanted = select i1 %greedy, i64 %spare, i64 %sized
  %chunk = call ptr @malloc (i64 %wanted)
  %refused = icmp eq ptr %chunk, null
  br i1 %refused, label %retry, label %adopt
retry:
  %minimal = call ptr @malloc (i64 %least)
  %exhausted = icmp eq ptr %minimal, null
  br i1 %exhausted, label %none, label %adopt
none:
  ret ptr null
adopt:
  %taken = phi ptr [ %chunk, %room ], [ %minimal, %retry ]
  %span = phi i64 [ %wanted, %room ], [ %least, %retry ]
  call void @__ada_collection_adjust(ptr %pool, i64 %span)
  %chain = getelementptr inbounds i8, ptr %pool, i64 528
  %older = load ptr, ptr %chain
  store ptr %older, ptr %taken  ; chunk header: the chunk before it
  store ptr %taken, ptr %chain
  %payload = getelementptr inbounds i8, ptr %taken, i64 16
  %second = getelementptr inbounds i8, ptr %payload, i64 %block
  %bump = getelementptr inbounds i8, ptr %pool, i64 512
  store ptr %second, ptr %bump
  %limit = getelementptr inbounds i8, ptr %taken, i64 %span
  %edge = getelementptr inbounds i8, ptr %pool, i64 520
  store ptr %limit, ptr %edge
  %doubled = shl i64 %span, 1
  store i64 %doubled, ptr %plan
  ret ptr %payload
}

; The slow half, kept out of line so the fast half needs no frame: one
; more chunk, or the RM 11.1 STORAGE_ERROR for a collection that cannot
; grow.  Two tasks that arrive here together each get a chunk and the
; loser's remainder is only unused, never unreachable -- it is chained.
define linkonce_odr noalias ptr @__ada_pool_grow(ptr %pool, i64 %block) uwtable noinline cold {
entry:
  %lock.grow = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.grow = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.grow = icmp ne i8 %shared.grow, 0
  br i1 %guarded.grow, label %spin.grow, label %held.grow
spin.grow:
  %was.grow = atomicrmw xchg ptr %lock.grow, i32 1 acquire, align 4
  %busy.grow = icmp ne i32 %was.grow, 0
  br i1 %busy.grow, label %spin.grow, label %held.grow
held.grow:
  %made = call ptr @__ada_pool_extend(ptr %pool, i64 %block)
  br i1 %guarded.grow, label %unlock.grow, label %answer
unlock.grow:
  store atomic i32 0, ptr %lock.grow release, align 4
  br label %answer
answer:
  %refused = icmp eq ptr %made, null
  br i1 %refused, label %exhausted, label %done
done:
  ret ptr %made
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; A request up to the largest class takes a block of its class, from
; the free list of the class or carved from the chunk; a larger one
; is its own malloc on the pool list of large blocks, so every byte
; of the collection stays reachable from the pool that reclaims it.
; The caller gives free the size it gave here, so the class is found
; again without a header on the block.
define linkonce_odr noalias ptr @__ada_pool_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %classed, label %large
classed:
  %none = icmp eq i64 %size, 0
  %least = select i1 %none, i64 1, i64 %size
  %under = sub i64 %least, 1
  %class = lshr i64 %under, 4
  %list = getelementptr inbounds ptr, ptr %pool, i64 %class  ; the free list of the class
  %steps = add i64 %class, 1
  %block = shl i64 %steps, 4  ; the class block
  %lock.get = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.get = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.get = icmp ne i8 %shared.get, 0
  br i1 %guarded.get, label %spin.get, label %held.get
spin.get:
  %was.get = atomicrmw xchg ptr %lock.get, i32 1 acquire, align 4
  %busy.get = icmp ne i32 %was.get, 0
  br i1 %busy.get, label %spin.get, label %held.get
held.get:
  %head = load ptr, ptr %list
  %recycled = icmp ne ptr %head, null
  br i1 %recycled, label %reuse, label %carve
reuse:
  %behind = load ptr, ptr %head  ; the link lives in the free block
  %live = getelementptr inbounds i8, ptr %head, i64 8
  store i64 0, ptr %live  ; recycled: no longer a free block
  store ptr %behind, ptr %list
  br label %release
carve:
  %at = getelementptr inbounds i8, ptr %pool, i64 512
  %here = load ptr, ptr %at
  %end = getelementptr inbounds i8, ptr %pool, i64 520
  %stop = load ptr, ptr %end
  %past = getelementptr i8, ptr %here, i64 %block
  %room = icmp ule ptr %past, %stop
  br i1 %room, label %take, label %spent
take:
  store ptr %past, ptr %at
  br label %release
release:
  %got = phi ptr [ %head, %reuse ], [ %here, %take ]
  br i1 %guarded.get, label %unlock.get, label %done
unlock.get:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %done
done:
  ret ptr %got
spent:
  br i1 %guarded.get, label %unlock.spent, label %empty
unlock.spent:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %empty
empty:
  %grown = call ptr @__ada_pool_grow(ptr %pool, i64 %block)
  ret ptr %grown
large:
  %whole = call ptr @__ada_pool_allocate_large(ptr %pool, i64 %size)
  ret ptr %whole
}

define linkonce_odr noalias ptr @__ada_pool_allocate_large(ptr %pool, i64 %size) uwtable noinline {
entry:
  %whole = add i64 %size, 16
  %node = call ptr @malloc (i64 %whole)
  %refused = icmp eq ptr %node, null
  br i1 %refused, label %exhausted, label %weigh
weigh:
  %lock.link = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr %lock.link, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %whole, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %whole)
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  %first = load ptr, ptr %large
  store ptr %first, ptr %node  ; the next large block
  %back = getelementptr inbounds i8, ptr %node, i64 8
  store ptr null, ptr %back  ; the one before it
  %some = icmp ne ptr %first, null
  br i1 %some, label %point, label %head
point:
  %behind = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %behind
  br label %head
head:
  store ptr %node, ptr %large
  br i1 %guarded.link, label %unlock.link, label %linked
unlock.link:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %linked
linked:
  %payload = getelementptr inbounds i8, ptr %node, i64 16
  ret ptr %payload
refuse:
  br i1 %guarded.link, label %unlock.refuse, label %refused.large
unlock.refuse:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %refused.large
refused.large:
  call void @free (ptr %node)
  br label %exhausted
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

@__stk_anchor = linkonce_odr thread_local(initialexec) global i64 0
@__stk_limit  = linkonce_odr thread_local(initialexec) global i64 0
; stack probe, slow path: establishes @__stack_floor
define linkonce_odr void @__ada_stack_check(i64 %size) uwtable noinline cold {
entry:
  %here_p = alloca i8
  %here = ptrtoint ptr %here_p to i64
  %a0 = load i64, ptr @__stk_anchor
  %fresh = icmp eq i64 %a0, 0
  br i1 %fresh, label %anchor, label %limit
anchor:
  store i64 %here, ptr @__stk_anchor
  br label %limit
limit:
  %a = phi i64 [%here, %anchor], [%a0, %entry]
  %l0 = load i64, ptr @__stk_limit
  %nolim = icmp eq i64 %l0, 0
  br i1 %nolim, label %query, label %check
query:
  %rl = alloca [2 x i64]
  %rc = call i32 @getrlimit(i32 3, ptr %rl)  ; RLIMIT_STACK
  %rc_ok = icmp eq i32 %rc, 0
  %cur = load i64, ptr %rl
  %inf = icmp eq i64 %cur, -1  ; RLIM_INFINITY
  %l1 = select i1 %inf, i64 1099511627776, i64 %cur  ; unlimited: 1 TiB
  %l2 = select i1 %rc_ok, i64 %l1, i64 8388608  ; unqueryable: 8 MiB
  store i64 %l2, ptr @__stk_limit
  br label %check
check:
  %l = phi i64 [%l2, %query], [%l0, %limit]
  %usable = sub i64 %l, 262144  ; limit less the safety margin
  %floor = sub i64 %a, %usable
  store i64 %floor, ptr @__stack_floor  ; publish for the fast half
  %reach = sub i64 %here, %size
  %room = icmp ugt i64 %reach, %floor
  br i1 %room, label %done, label %raise
done:
  ret void
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; The secondary stack: one per task, four thread-local words
@__ss_first = linkonce_odr thread_local(initialexec) global ptr null
@__ss_chunk = linkonce_odr thread_local(initialexec) global ptr null
@__ss_top   = linkonce_odr thread_local(initialexec) global i64 0
@__ss_limit = linkonce_odr thread_local(initialexec) global i64 0

; chunk header: { ptr next; i64 capacity }; capacity doubles, capped
define linkonce_odr ptr @__ada_ss_chunk_new(ptr %previous, i64 %need) uwtable {
entry:
  %have_previous = icmp ne ptr %previous, null
  br i1 %have_previous, label %inherit, label %initial
inherit:
  %previous_next = load ptr, ptr %previous
  %previous_capacity_slot = getelementptr inbounds i8, ptr %previous, i64 8
  %previous_capacity = load i64, ptr %previous_capacity_slot
  %doubled = shl i64 %previous_capacity, 1
  %over_cap = icmp ugt i64 %doubled, 8388608
  %bounded = select i1 %over_cap, i64 8388608, i64 %doubled
  br label %size
initial:
  br label %size
size:
  %next = phi ptr [ null, %initial ], [ %previous_next, %inherit ]
  %wanted = phi i64 [ 16384, %initial ], [ %bounded, %inherit ]
  %tight = icmp ult i64 %wanted, %need
  %capacity = select i1 %tight, i64 %need, i64 %wanted
  %bytes = add i64 %capacity, 16
  %chunk = call ptr @malloc (i64 %bytes)
  %failed = icmp eq ptr %chunk, null
  br i1 %failed, label %raise, label %fill
fill:
  store ptr %next, ptr %chunk
  %capacity_slot = getelementptr inbounds i8, ptr %chunk, i64 8
  store i64 %capacity, ptr %capacity_slot
  br i1 %have_previous, label %link, label %head
link:
  store ptr %chunk, ptr %previous
  br label %done
head:
  store ptr %chunk, ptr @__ss_first
  br label %done
done:
  ret ptr %chunk
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; cold path: scan chunks for one large enough, else allocate
define linkonce_odr ptr @__ada_ss_extend(i64 %need) noinline uwtable {
entry:
  %current = load ptr, ptr @__ss_chunk
  %stack_is_empty = icmp eq ptr %current, null
  br i1 %stack_is_empty, label %from_head, label %from_current
from_head:
  %head = load ptr, ptr @__ss_first
  br label %scan
from_current:
  %after_current = load ptr, ptr %current
  br label %scan
scan:
  %cursor = phi ptr [ %head, %from_head ], [ %after_current, %from_current ], [ %after_cursor, %too_small ]
  %tail = phi ptr [ null, %from_head ], [ %current, %from_current ], [ %cursor, %too_small ]
  %exhausted = icmp eq ptr %cursor, null
  br i1 %exhausted, label %create, label %measure
measure:
  %cursor_capacity_slot = getelementptr inbounds i8, ptr %cursor, i64 8
  %cursor_capacity = load i64, ptr %cursor_capacity_slot
  %roomy = icmp uge i64 %cursor_capacity, %need
  br i1 %roomy, label %adopt, label %too_small
too_small:
  %after_cursor = load ptr, ptr %cursor
  br label %scan
create:
  %made = call ptr @__ada_ss_chunk_new(ptr %tail, i64 %need)
  br label %adopt
adopt:
  %target = phi ptr [ %cursor, %measure ], [ %made, %create ]
  store ptr %target, ptr @__ss_chunk
  %target_capacity_slot = getelementptr inbounds i8, ptr %target, i64 8
  %target_capacity = load i64, ptr %target_capacity_slot
  %target_payload = getelementptr inbounds i8, ptr %target, i64 16
  %target_base = ptrtoint ptr %target_payload to i64
  %target_limit = add i64 %target_base, %target_capacity
  store i64 %target_limit, ptr @__ss_limit
  %end = add i64 %target_base, %need
  store i64 %end, ptr @__ss_top
  ret ptr %target_payload
}

; fast path allocation; a zero-byte request still gets one cell
define linkonce_odr ptr @__ada_sec_stack_alloc(i64 %size) uwtable {
entry:
  %padded = add i64 %size, 7
  %rounded = and i64 %padded, -8
  %is_empty_request = icmp eq i64 %rounded, 0
  %need = select i1 %is_empty_request, i64 8, i64 %rounded
  %top = load i64, ptr @__ss_top
  %end = add i64 %top, %need
  %limit = load i64, ptr @__ss_limit
  %fits = icmp ule i64 %end, %limit
  br i1 %fits, label %take, label %grow
take:
  store i64 %end, ptr @__ss_top
  %at = inttoptr i64 %top to ptr
  ret ptr %at
grow:
  %grown = call ptr @__ada_ss_extend(i64 %need)
  ret ptr %grown
}

; a mark: current chunk, bump pointer and its limit, restored as they
; were, so a release reads nothing
define linkonce_odr { ptr, i64, i64 } @__ada_sec_stack_mark() nounwind willreturn memory(read) {
entry:
  %chunk = load ptr, ptr @__ss_chunk
  %top = load i64, ptr @__ss_top
  %limit = load i64, ptr @__ss_limit
  %mark0 = insertvalue { ptr, i64, i64 } undef, ptr %chunk, 0
  %mark1 = insertvalue { ptr, i64, i64 } %mark0, i64 %top, 1
  %mark2 = insertvalue { ptr, i64, i64 } %mark1, i64 %limit, 2
  ret { ptr, i64, i64 } %mark2
}

define linkonce_odr void @__ada_sec_stack_release({ ptr, i64, i64 } %mark) nounwind willreturn {
entry:
  %chunk = extractvalue { ptr, i64, i64 } %mark, 0
  %top = extractvalue { ptr, i64, i64 } %mark, 1
  %limit = extractvalue { ptr, i64, i64 } %mark, 2
  store ptr %chunk, ptr @__ss_chunk
  store i64 %top, ptr @__ss_top
  store i64 %limit, ptr @__ss_limit
  ret void
}

; Exception handling runtime
; ---- Raising an exception: a single-phase forced unwind, which runs
;      each protected frame's landing pad and stops at the first that
;      keeps the exception; the stop function reports and terminates
;      when the walk runs out of stack ----
@__ada_unwind_exception = linkonce_odr thread_local(initialexec) global { i64, ptr, [6 x i64] } { i64 4702955620516648019, ptr null, [6 x i64] zeroinitializer }, align 16

define linkonce_odr i32 @__ada_unwind_stop(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context, ptr %argument) nounwind uwtable {
  %at_end_bit = and i32 %actions, 16  ; _UA_END_OF_STACK
  %at_end = icmp ne i32 %at_end_bit, 0
  br i1 %at_end, label %unhandled, label %keep_going
unhandled:
  call void @__ada_report_unhandled()
  unreachable
keep_going:
  ret i32 0  ; _URC_NO_REASON
}

define linkonce_odr void @__ada_report_unhandled() noreturn nounwind cold {
entry:
  %exc_name = load ptr, ptr @__current_exception
  %detail = load ptr, ptr @__reported_detail
  %silent = icmp eq ptr %detail, null
  br i1 %silent, label %report, label %measure
measure:
  %measured = call i64 @strlen(ptr %detail)
  br label %report
report:
  %length = phi i64 [ 0, %entry ], [ %measured, %measure ]
  %format = call ptr @__ada_occurrence_format(ptr %detail, i64 %length)
  %precision = trunc i64 %length to i32
  call i32 (ptr, ...) @printf (ptr %format, ptr @.occurrence.unhandled, ptr %exc_name, i32 %precision, ptr %detail)
  call void @exit (i32 1)
  unreachable
}

define linkonce_odr void @__ada_raise(i64 %exc_id) uwtable noinline cold {
entry:
  %idp = inttoptr i64 %exc_id to ptr
  store ptr %idp, ptr @__current_exception
  %pending = load ptr, ptr @__pending_detail
  store ptr %pending, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  %site_p = call ptr @llvm.returnaddress(i32 0)
  %site = ptrtoint ptr %site_p to i64
  %slot_p = call ptr @llvm.addressofreturnaddress.p0()
  %slot = ptrtoint ptr %slot_p to i64
  %sp0 = add i64 %slot, 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %known, label %unknown
known:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %state = load i64, ptr %state_p
  %is_leap = icmp eq i64 %state, 1
  br i1 %is_leap, label %try_leap, label %settled
settled:
  %is_never = icmp eq i64 %state, 2
  br i1 %is_never, label %go_slow, label %unknown
try_leap:
  %ok = call i64 @__ada_unwind_prepare(ptr %row, i64 %sp0)
  %valid = icmp ne i64 %ok, 0
  br i1 %valid, label %leap, label %unknown
unknown:
  call void @__ada_unwind_record(i64 %site, i64 %sp0)
  br label %go_slow
leap:
  %blk = ptrtoint ptr @__ada_unwind_block to i64
  musttail call void @__ada_unwind_leap(i64 %blk)
  ret void
go_slow:
  %reason = tail call i32 @_Unwind_ForcedUnwind(ptr @__ada_unwind_exception,
      ptr @__ada_unwind_stop, ptr null)
  ret void
}

; ---- Choosing a frame's landing pad: a per-task direct-mapped cache
;      over the frame tables, so a site is decoded once and not once
;      per raise ----
@__ada_unwind_cache = linkonce_odr thread_local(initialexec) global [128 x { i64, i64 }] zeroinitializer, align 16

define linkonce_odr i32 @__ada_personality(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context) nounwind uwtable {
entry:
  %at_insn = alloca i32, align 4
  %searching = and i32 %actions, 1
  %in_search = icmp ne i32 %searching, 0
  br i1 %in_search, label %onward, label %resolve
resolve:
  store i32 0, ptr %at_insn
  %ip = call i64 @_Unwind_GetIPInfo(ptr %context, ptr %at_insn)
  %before = load i32, ptr %at_insn
  %is_before = icmp ne i32 %before, 0
  %step = select i1 %is_before, i64 0, i64 1
  %site = sub i64 %ip, %step
  %row = lshr i64 %site, 4
  %slot = and i64 %row, 127
  %tagp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 0
  %padp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 1
  %tag = load i64, ptr %tagp
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %remembered, label %decode
remembered:
  %pad = load i64, ptr %padp
  %passes_through = icmp eq i64 %pad, 0
  br i1 %passes_through, label %onward, label %install
install:
  %object = ptrtoint ptr %exception to i64
  call void @_Unwind_SetGR(ptr %context, i32 0, i64 %object)
  call void @_Unwind_SetGR(ptr %context, i32 1, i64 0)
  call void @_Unwind_SetIP(ptr %context, i64 %pad)
  ret i32 7
onward:
  ret i32 8
decode:
  %verdict = call i32 @__gcc_personality_v0(i32 %version, i32 %actions,
      i64 %class, ptr %exception, ptr %context)
  %took_it = icmp eq i32 %verdict, 7
  %passed = icmp eq i32 %verdict, 8
  %answered = or i1 %took_it, %passed
  br i1 %answered, label %remember, label %verbatim
remember:
  %found = call i64 @_Unwind_GetIP(ptr %context)
  %learned = select i1 %took_it, i64 %found, i64 0
  store i64 %learned, ptr %padp
  store i64 %site, ptr %tagp
  ret i32 %verdict
verbatim:
  ret i32 %verdict
}

@__ada_unwind_path = linkonce_odr thread_local(initialexec) global [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }] zeroinitializer, align 16
@__ada_unwind_block = linkonce_odr thread_local(initialexec) global [10 x i64] zeroinitializer, align 16
define linkonce_odr void @__ada_unwind_leap(i64 %blk) naked noinline nounwind {
  call void asm sideeffect "movq (%rdi), %rax\0A\09testb $$1, %al\0A\09je 1f\0A\09movq 8(%rdi), %rbx\0A1:\0A\09testb $$2, %al\0A\09je 2f\0A\09movq 16(%rdi), %rbp\0A2:\0A\09testb $$4, %al\0A\09je 3f\0A\09movq 24(%rdi), %r12\0A3:\0A\09testb $$8, %al\0A\09je 4f\0A\09movq 32(%rdi), %r13\0A4:\0A\09testb $$16, %al\0A\09je 5f\0A\09movq 40(%rdi), %r14\0A5:\0A\09testb $$32, %al\0A\09je 6f\0A\09movq 48(%rdi), %r15\0A6:\0A\09movq 72(%rdi), %rax\0A\09movq 64(%rdi), %rcx\0A\09movq 56(%rdi), %rsp\0A\09xorl %edx, %edx\0A\09jmpq *%rcx", ""()
  unreachable
}
define linkonce_odr i64 @__ada_unwind_prepare(ptr %row, i64 %sp0) nounwind {
entry:
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  %nf = load i64, ptr %nf_p
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  %pad = load i64, ptr %pad_p
  br label %frame
frame:
  %i = phi i64 [ 0, %entry ], [ %i_next, %frame_done ]
  %cfa = phi i64 [ %sp0, %entry ], [ %cfa_next, %frame_done ]
  %mask = phi i64 [ 0, %entry ], [ %mask_next, %frame_done ]
  %done = icmp uge i64 %i, %nf
  br i1 %done, label %commit, label %check
check:
  %ra_want_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  %ra_want = load i64, ptr %ra_want_p
  %k_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 1
  %k = load i64, ptr %k_p
  %cfa_next = add i64 %cfa, %k
  %rao_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa_next, %rao
  %ra_ptr = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr
  %same = icmp eq i64 %ra, %ra_want
  br i1 %same, label %saves, label %fail
saves:
  %m_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 3
  %m = load i64, ptr %m_p
  %mask_next = or i64 %mask, %m
  br label %reg
reg:
  %j = phi i64 [ 0, %saves ], [ %j_next, %reg_next ]
  %j_done = icmp uge i64 %j, 6
  br i1 %j_done, label %frame_done, label %reg_test
reg_test:
  %bit = shl i64 1, %j
  %has = and i64 %m, %bit
  %saved = icmp ne i64 %has, 0
  br i1 %saved, label %reg_load, label %reg_next
reg_load:
  %j4 = add i64 %j, 4
  %o_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %j4
  %o = load i64, ptr %o_p
  %addr = add i64 %cfa_next, %o
  %v_ptr = inttoptr i64 %addr to ptr
  %v = load i64, ptr %v_ptr
  %b_ix = add i64 %j, 1
  %b_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 %b_ix
  store i64 %v, ptr %b_p
  br label %reg_next
reg_next:
  %j_next = add i64 %j, 1
  br label %reg
frame_done:
  %i_next = add i64 %i, 1
  br label %frame
commit:
  store i64 %mask, ptr @__ada_unwind_block
  %sp_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 7
  store i64 %cfa, ptr %sp_p
  %padslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 8
  store i64 %pad, ptr %padslot
  %exc = ptrtoint ptr @__ada_unwind_exception to i64
  %excslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 9
  store i64 %exc, ptr %excslot
  ret i64 1
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_read_uleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  ret i64 %val2
}
define linkonce_odr i64 @__ada_eh_read_sleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  %has_room = icmp ult i64 %shift2, 64
  %sign = and i64 %b64, 64
  %negative = icmp ne i64 %sign, 0
  %do_ext = and i1 %negative, %has_room
  %sh_ext = select i1 %has_room, i64 %shift2, i64 0
  %ones = shl i64 -1, %sh_ext
  %extended = or i64 %val2, %ones
  %res = select i1 %do_ext, i64 %extended, i64 %val2
  ret i64 %res
}
define linkonce_odr i64 @__ada_eh_read_pointer(ptr %cur, i64 %enc) nounwind {
entry:
  %p = load ptr, ptr %cur
  %p_i = ptrtoint ptr %p to i64
  %low = and i64 %enc, 15
  %app = and i64 %enc, 112
  %abs = icmp eq i64 %app, 0
  %pcrel = icmp eq i64 %app, 16
  %app_ok = or i1 %abs, %pcrel
  br i1 %app_ok, label %size, label %fail
size:
  switch i64 %low, label %fail [
    i64 0, label %d8
    i64 4, label %d8
    i64 12, label %d8
    i64 3, label %d4u
    i64 11, label %d4s
  ]
d4u:
  %vu32 = load i32, ptr %p, align 1
  %vu = zext i32 %vu32 to i64
  br label %join
d4s:
  %vs32 = load i32, ptr %p, align 1
  %vs = sext i32 %vs32 to i64
  br label %join
d8:
  %v64 = load i64, ptr %p, align 1
  br label %join
join:
  %val = phi i64 [ %vu, %d4u ], [ %vs, %d4s ], [ %v64, %d8 ]
  %adv = phi i64 [ 4, %d4u ], [ 4, %d4s ], [ 8, %d8 ]
  %pn = getelementptr i8, ptr %p, i64 %adv
  store ptr %pn, ptr %cur
  %base = select i1 %pcrel, i64 %p_i, i64 0
  %raw = add i64 %base, %val
  %null_raw = icmp eq i64 %raw, 0
  br i1 %null_raw, label %fail, label %maybe_ind
maybe_ind:
  %indbit = and i64 %enc, 128
  %ind = icmp ne i64 %indbit, 0
  br i1 %ind, label %deref, label %direct
deref:
  %slot_ptr = inttoptr i64 %raw to ptr
  %final = load i64, ptr %slot_ptr, align 8
  ret i64 %final
direct:
  ret i64 %raw
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_reg_slot(i64 %reg) nounwind {
entry:
  switch i64 %reg, label %none [
    i64 3, label %s0
    i64 6, label %s1
    i64 12, label %s2
    i64 13, label %s3
    i64 14, label %s4
    i64 15, label %s5
    i64 16, label %s6
  ]
s0:
  ret i64 0
s1:
  ret i64 1
s2:
  ret i64 2
s3:
  ret i64 3
s4:
  ret i64 4
s5:
  ret i64 5
s6:
  ret i64 6
none:
  ret i64 -1
}
define linkonce_odr i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta) nounwind {
entry:
  %cur = alloca ptr, align 8
  %len32 = load i32, ptr %cie, align 1
  %huge = icmp eq i32 %len32, -1
  br i1 %huge, label %fail, label %len_ok
len_ok:
  %len = zext i32 %len32 to i64
  %cie_i = ptrtoint ptr %cie to i64
  %body_i = add i64 %cie_i, 4
  %end_i = add i64 %body_i, %len
  %id_p = getelementptr i8, ptr %cie, i64 4
  %id = load i32, ptr %id_p, align 1
  %is_cie = icmp eq i32 %id, 0
  br i1 %is_cie, label %id_ok, label %fail
id_ok:
  %v_p = getelementptr i8, ptr %cie, i64 8
  %v = load i8, ptr %v_p, align 1
  %v1 = icmp eq i8 %v, 1
  %v3 = icmp eq i8 %v, 3
  %v_ok = or i1 %v1, %v3
  br i1 %v_ok, label %find_nul, label %fail
find_nul:
  %aug0 = getelementptr i8, ptr %cie, i64 9
  br label %nul
nul:
  %np = phi ptr [ %aug0, %find_nul ], [ %npn, %nul_more ]
  %c = load i8, ptr %np, align 1
  %endstr = icmp eq i8 %c, 0
  br i1 %endstr, label %fields, label %nul_more
nul_more:
  %npn = getelementptr i8, ptr %np, i64 1
  br label %nul
fields:
  %after_nul = getelementptr i8, ptr %np, i64 1
  store ptr %after_nul, ptr %cur
  %code = call i64 @__ada_eh_read_uleb(ptr %cur)
  %data = call i64 @__ada_eh_read_sleb(ptr %cur)
  %ra = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ra_ok = icmp eq i64 %ra, 16
  br i1 %ra_ok, label %defaults, label %fail
defaults:
  %m0 = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  store i64 %code, ptr %m0
  %m1 = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  store i64 %data, ptr %m1
  %m2 = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  store i64 0, ptr %m2
  %m3 = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  store i64 0, ptr %m3
  %m5 = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  store i64 %end_i, ptr %m5
  %m6 = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  store i64 0, ptr %m6
  %a0 = load i8, ptr %aug0, align 1
  %noaug = icmp eq i8 %a0, 0
  br i1 %noaug, label %plain, label %need_z
plain:
  %ip = load ptr, ptr %cur
  %ip_i = ptrtoint ptr %ip to i64
  %m4a = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %ip_i, ptr %m4a
  ret i64 0
need_z:
  %isz = icmp eq i8 %a0, 122
  br i1 %isz, label %zed, label %fail
zed:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %adp = load ptr, ptr %cur
  %adp_i = ptrtoint ptr %adp to i64
  %instr_i = add i64 %adp_i, %alen
  %m4b = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %instr_i, ptr %m4b
  store i64 1, ptr %m6
  %aug1 = getelementptr i8, ptr %aug0, i64 1
  br label %ach
ach:
  %ap = phi ptr [ %aug1, %zed ], [ %apn, %ach_next ]
  %ac = load i8, ptr %ap, align 1
  switch i8 %ac, label %fail [
    i8 0, label %done
    i8 80, label %pers
    i8 76, label %lsda
    i8 82, label %renc
  ]
pers:
  %pe_p = load ptr, ptr %cur
  %pe = load i8, ptr %pe_p, align 1
  %pe_n = getelementptr i8, ptr %pe_p, i64 1
  store ptr %pe_n, ptr %cur
  %pe64 = zext i8 %pe to i64
  %pv = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %pe64)
  %pv0 = icmp eq i64 %pv, 0
  br i1 %pv0, label %fail, label %pers_ok
pers_ok:
  store i64 %pv, ptr %m2
  br label %ach_next
lsda:
  %lp = load ptr, ptr %cur
  %lp_n = getelementptr i8, ptr %lp, i64 1
  store ptr %lp_n, ptr %cur
  br label %ach_next
renc:
  %rp = load ptr, ptr %cur
  %re = load i8, ptr %rp, align 1
  %rp_n = getelementptr i8, ptr %rp, i64 1
  store ptr %rp_n, ptr %cur
  %re64 = zext i8 %re to i64
  store i64 %re64, ptr %m3
  br label %ach_next
ach_next:
  %apn = getelementptr i8, ptr %ap, i64 1
  br label %ach
done:
  ret i64 0
fail:
  ret i64 1
}
define linkonce_odr i64 @__ada_eh_frame_rules(i64 %pc_begin, i64 %target, ptr %ci_start, ptr %ci_end, ptr %fi_start, ptr %fi_end, i64 %code_align, i64 %data_align, i64 %lax, ptr %out) nounwind {
entry:
  %cur = alloca ptr, align 8
  %loc = alloca i64, align 8
  %cfa_reg = alloca i64, align 8
  %cfa_off = alloca i64, align 8
  %mask = alloca i64, align 8
  %offs = alloca [7 x i64], align 8
  %cie_mask = alloca i64, align 8
  %cie_offs = alloca [7 x i64], align 8
  %rs_creg = alloca [4 x i64], align 8
  %rs_coff = alloca [4 x i64], align 8
  %rs_mask = alloca [4 x i64], align 8
  %rs_offs = alloca [28 x i64], align 8
  %rs_top = alloca i64, align 8
  %phase = alloca i64, align 8
  %strict = icmp eq i64 %lax, 0
  store ptr %ci_start, ptr %cur
  store i64 %pc_begin, ptr %loc
  store i64 0, ptr %cfa_reg
  store i64 0, ptr %cfa_off
  store i64 0, ptr %mask
  store i64 0, ptr %cie_mask
  store i64 0, ptr %rs_top
  store i64 0, ptr %phase
  br label %step
step:
  %p = load ptr, ptr %cur
  %ph = load i64, ptr %phase
  %in_cie = icmp eq i64 %ph, 0
  %pend = select i1 %in_cie, ptr %ci_end, ptr %fi_end
  %p_i = ptrtoint ptr %p to i64
  %e_i = ptrtoint ptr %pend to i64
  %more = icmp ult i64 %p_i, %e_i
  br i1 %more, label %fetch, label %phase_end
phase_end:
  br i1 %in_cie, label %to_fde, label %finish
to_fde:
  %m0 = load i64, ptr %mask
  store i64 %m0, ptr %cie_mask
  br label %snap
snap:
  %si = phi i64 [ 0, %to_fde ], [ %si_n, %snap ]
  %s_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %si
  %s_v = load i64, ptr %s_src
  %s_dst = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %si
  store i64 %s_v, ptr %s_dst
  %si_n = add i64 %si, 1
  %s_done = icmp uge i64 %si_n, 7
  br i1 %s_done, label %snapped, label %snap
snapped:
  store ptr %fi_start, ptr %cur
  store i64 1, ptr %phase
  br label %step
fetch:
  %op8 = load i8, ptr %p, align 1
  %p1 = getelementptr i8, ptr %p, i64 1
  store ptr %p1, ptr %cur
  %op = zext i8 %op8 to i64
  %hi = lshr i64 %op, 6
  switch i64 %hi, label %ext [
    i64 1, label %adv_small
    i64 2, label %off_small
    i64 3, label %restore_op
  ]
adv_small:
  %d_s = and i64 %op, 63
  br label %advance
adv1:
  %pa1 = load ptr, ptr %cur
  %b1 = load i8, ptr %pa1, align 1
  %pa1n = getelementptr i8, ptr %pa1, i64 1
  store ptr %pa1n, ptr %cur
  %d1 = zext i8 %b1 to i64
  br label %advance
adv2:
  %pa2 = load ptr, ptr %cur
  %b2 = load i16, ptr %pa2, align 1
  %pa2n = getelementptr i8, ptr %pa2, i64 2
  store ptr %pa2n, ptr %cur
  %d2 = zext i16 %b2 to i64
  br label %advance
adv4:
  %pa4 = load ptr, ptr %cur
  %b4 = load i32, ptr %pa4, align 1
  %pa4n = getelementptr i8, ptr %pa4, i64 4
  store ptr %pa4n, ptr %cur
  %d4 = zext i32 %b4 to i64
  br label %advance
advance:
  %adelta = phi i64 [ %d_s, %adv_small ], [ %d1, %adv1 ], [ %d2, %adv2 ], [ %d4, %adv4 ]
  %scaled = mul i64 %adelta, %code_align
  %l0 = load i64, ptr %loc
  %l1 = add i64 %l0, %scaled
  store i64 %l1, ptr %loc
  %past = icmp ugt i64 %l1, %target
  %stop = and i1 %past, %strict
  br i1 %stop, label %finish, label %step
off_small:
  %r_s = and i64 %op, 63
  %n_s = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_s = mul i64 %n_s, %data_align
  br label %setrule
off_ext:
  %r_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_e = mul i64 %n_e, %data_align
  br label %setrule
off_sf:
  %r_f = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_f = call i64 @__ada_eh_read_sleb(ptr %cur)
  %o_f = mul i64 %n_f, %data_align
  br label %setrule
setrule:
  %sreg = phi i64 [ %r_s, %off_small ], [ %r_e, %off_ext ], [ %r_f, %off_sf ]
  %soff = phi i64 [ %o_s, %off_small ], [ %o_e, %off_ext ], [ %o_f, %off_sf ]
  %slot = call i64 @__ada_eh_reg_slot(i64 %sreg)
  %untracked = icmp slt i64 %slot, 0
  br i1 %untracked, label %step, label %set2
set2:
  %m1 = load i64, ptr %mask
  %bit = shl i64 1, %slot
  %m2 = or i64 %m1, %bit
  store i64 %m2, ptr %mask
  %o_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot
  store i64 %soff, ptr %o_p
  br label %step
restore_op:
  %r_r = and i64 %op, 63
  br label %dorestore
restore_ext:
  %r_x = call i64 @__ada_eh_read_uleb(ptr %cur)
  br label %dorestore
dorestore:
  %rreg = phi i64 [ %r_r, %restore_op ], [ %r_x, %restore_ext ]
  %ph_r = load i64, ptr %phase
  %in_cie_r = icmp eq i64 %ph_r, 0
  br i1 %in_cie_r, label %refuse, label %dorestore2
dorestore2:
  %slot_r = call i64 @__ada_eh_reg_slot(i64 %rreg)
  %untracked_r = icmp slt i64 %slot_r, 0
  br i1 %untracked_r, label %step, label %dorestore3
dorestore3:
  %cm = load i64, ptr %cie_mask
  %cbit = shl i64 1, %slot_r
  %chas = and i64 %cm, %cbit
  %m3 = load i64, ptr %mask
  %cinv = xor i64 %cbit, -1
  %m3c = and i64 %m3, %cinv
  %m4 = or i64 %m3c, %chas
  store i64 %m4, ptr %mask
  %co_p = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %slot_r
  %cov = load i64, ptr %co_p
  %o_p2 = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot_r
  store i64 %cov, ptr %o_p2
  br label %step
ext:
  switch i64 %op, label %refuse [
    i64 0, label %step
    i64 2, label %adv1
    i64 3, label %adv2
    i64 4, label %adv4
    i64 5, label %off_ext
    i64 6, label %restore_ext
    i64 7, label %undef_op
    i64 8, label %sameval
    i64 9, label %reg_op
    i64 10, label %remember
    i64 11, label %recall
    i64 12, label %def_cfa
    i64 13, label %def_cfa_reg
    i64 14, label %def_cfa_off
    i64 15, label %cfa_expr
    i64 16, label %expr_op
    i64 17, label %off_sf
    i64 18, label %def_cfa_sf
    i64 19, label %def_cfa_off_sf
    i64 20, label %val_off
    i64 21, label %val_off_sf
    i64 22, label %val_expr
    i64 46, label %args_size
  ]
undef_op:
  %r_u = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_u = call i64 @__ada_eh_reg_slot(i64 %r_u)
  %tracked_u = icmp sge i64 %slot_u, 0
  br i1 %tracked_u, label %refuse, label %step
sameval:
  %r_v = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_v = call i64 @__ada_eh_reg_slot(i64 %r_v)
  %untracked_v = icmp slt i64 %slot_v, 0
  br i1 %untracked_v, label %step, label %sameval2
sameval2:
  %is_ra = icmp eq i64 %slot_v, 6
  br i1 %is_ra, label %refuse, label %sameval3
sameval3:
  %vbit = shl i64 1, %slot_v
  %vinv = xor i64 %vbit, -1
  %m5 = load i64, ptr %mask
  %m6 = and i64 %m5, %vinv
  store i64 %m6, ptr %mask
  br label %step
reg_op:
  %r_a = call i64 @__ada_eh_read_uleb(ptr %cur)
  %r_b = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_a = call i64 @__ada_eh_reg_slot(i64 %r_a)
  %tracked_a = icmp sge i64 %slot_a, 0
  br i1 %tracked_a, label %refuse, label %step
remember:
  %t = load i64, ptr %rs_top
  %full = icmp uge i64 %t, 4
  br i1 %full, label %refuse, label %push
push:
  %cr_now = load i64, ptr %cfa_reg
  %rc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t
  store i64 %cr_now, ptr %rc_p
  %co_now = load i64, ptr %cfa_off
  %ro_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t
  store i64 %co_now, ptr %ro_p
  %m_now = load i64, ptr %mask
  %rm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t
  store i64 %m_now, ptr %rm_p
  %t7 = mul i64 %t, 7
  br label %push_reg
push_reg:
  %pi = phi i64 [ 0, %push ], [ %pi_n, %push_reg ]
  %ps = getelementptr [7 x i64], ptr %offs, i64 0, i64 %pi
  %pv2 = load i64, ptr %ps
  %pdx = add i64 %t7, %pi
  %pd = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %pdx
  store i64 %pv2, ptr %pd
  %pi_n = add i64 %pi, 1
  %p_done = icmp uge i64 %pi_n, 7
  br i1 %p_done, label %pushed, label %push_reg
pushed:
  %t1 = add i64 %t, 1
  store i64 %t1, ptr %rs_top
  br label %step
recall:
  %t2 = load i64, ptr %rs_top
  %none = icmp eq i64 %t2, 0
  br i1 %none, label %refuse, label %pop
pop:
  %t3 = sub i64 %t2, 1
  store i64 %t3, ptr %rs_top
  %qc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t3
  %qc = load i64, ptr %qc_p
  store i64 %qc, ptr %cfa_reg
  %qo_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t3
  %qo = load i64, ptr %qo_p
  store i64 %qo, ptr %cfa_off
  %qm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t3
  %qm = load i64, ptr %qm_p
  store i64 %qm, ptr %mask
  %t37 = mul i64 %t3, 7
  br label %pop_reg
pop_reg:
  %qi = phi i64 [ 0, %pop ], [ %qi_n, %pop_reg ]
  %qdx = add i64 %t37, %qi
  %qs = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %qdx
  %qv = load i64, ptr %qs
  %qd = getelementptr [7 x i64], ptr %offs, i64 0, i64 %qi
  store i64 %qv, ptr %qd
  %qi_n = add i64 %qi, 1
  %q_done = icmp uge i64 %qi_n, 7
  br i1 %q_done, label %step, label %pop_reg
def_cfa:
  %cr = call i64 @__ada_eh_read_uleb(ptr %cur)
  %co = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr, ptr %cfa_reg
  store i64 %co, ptr %cfa_off
  br label %step
def_cfa_reg:
  %cr2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr2, ptr %cfa_reg
  br label %step
def_cfa_off:
  %co2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %co2, ptr %cfa_off
  br label %step
cfa_expr:
  %el = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep = load ptr, ptr %cur
  %ep_n = getelementptr i8, ptr %ep, i64 %el
  store ptr %ep_n, ptr %cur
  br i1 %strict, label %refuse, label %step
expr_op:
  %er = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep2 = load ptr, ptr %cur
  %ep2_n = getelementptr i8, ptr %ep2, i64 %el2
  store ptr %ep2_n, ptr %cur
  %slot_e = call i64 @__ada_eh_reg_slot(i64 %er)
  %tracked_e = icmp sge i64 %slot_e, 0
  %bad_e = and i1 %tracked_e, %strict
  br i1 %bad_e, label %refuse, label %step
def_cfa_sf:
  %cr3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n3 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co3 = mul i64 %n3, %data_align
  store i64 %cr3, ptr %cfa_reg
  store i64 %co3, ptr %cfa_off
  br label %step
def_cfa_off_sf:
  %n4 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co4 = mul i64 %n4, %data_align
  store i64 %co4, ptr %cfa_off
  br label %step
val_off:
  %rv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_w = call i64 @__ada_eh_reg_slot(i64 %rv)
  %tracked_w = icmp sge i64 %slot_w, 0
  %bad_w = and i1 %tracked_w, %strict
  br i1 %bad_w, label %refuse, label %step
val_off_sf:
  %rv2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv2 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %slot_x = call i64 @__ada_eh_reg_slot(i64 %rv2)
  %tracked_x = icmp sge i64 %slot_x, 0
  %bad_x = and i1 %tracked_x, %strict
  br i1 %bad_x, label %refuse, label %step
val_expr:
  %rv3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep3 = load ptr, ptr %cur
  %ep3_n = getelementptr i8, ptr %ep3, i64 %el3
  store ptr %ep3_n, ptr %cur
  %slot_y = call i64 @__ada_eh_reg_slot(i64 %rv3)
  %tracked_y = icmp sge i64 %slot_y, 0
  %bad_y = and i1 %tracked_y, %strict
  br i1 %bad_y, label %refuse, label %step
args_size:
  %asz = call i64 @__ada_eh_read_uleb(ptr %cur)
  %asz_bad = icmp ne i64 %asz, 0
  br i1 %asz_bad, label %refuse, label %step
finish:
  br i1 %strict, label %strict_out, label %lax_out
lax_out:
  ret i64 0
strict_out:
  %fcr = load i64, ptr %cfa_reg
  %on_rsp = icmp eq i64 %fcr, 7
  br i1 %on_rsp, label %chk_off, label %refuse
chk_off:
  %fco = load i64, ptr %cfa_off
  %zero_off = icmp eq i64 %fco, 0
  br i1 %zero_off, label %refuse, label %chk_align
chk_align:
  %misal = and i64 %fco, 7
  %misaligned = icmp ne i64 %misal, 0
  br i1 %misaligned, label %refuse, label %chk_size
chk_size:
  %toobig = icmp ugt i64 %fco, 1048576
  br i1 %toobig, label %refuse, label %chk_ra
chk_ra:
  %fm = load i64, ptr %mask
  %ra_rule = and i64 %fm, 64
  %no_ra = icmp eq i64 %ra_rule, 0
  br i1 %no_ra, label %refuse, label %emit_out
emit_out:
  %o1 = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  store i64 %fco, ptr %o1
  %ra_off_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 6
  %ra_off = load i64, ptr %ra_off_p
  %o2 = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  store i64 %ra_off, ptr %o2
  %saves_only = and i64 %fm, 63
  %o3 = getelementptr [10 x i64], ptr %out, i64 0, i64 3
  store i64 %saves_only, ptr %o3
  br label %emit_offs
emit_offs:
  %ei = phi i64 [ 0, %emit_out ], [ %ei_n, %emit_offs ]
  %e_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %ei
  %e_v = load i64, ptr %e_src
  %ei4 = add i64 %ei, 4
  %e_dst = getelementptr [10 x i64], ptr %out, i64 0, i64 %ei4
  store i64 %e_v, ptr %e_dst
  %ei_n = add i64 %ei, 1
  %e_done = icmp uge i64 %ei_n, 6
  br i1 %e_done, label %emitted, label %emit_offs
emitted:
  ret i64 0
refuse:
  ret i64 1
}
define linkonce_odr void @__ada_unwind_record(i64 %site, i64 %sp0) nounwind {
entry:
  %bases = alloca [3 x i64], align 8
  %meta = alloca [8 x i64], align 8
  %out = alloca [10 x i64], align 8
  %cur = alloca ptr, align 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %vacant = icmp eq i64 %tag, 0
  %ours = icmp eq i64 %tag, %site
  %claimable = or i1 %vacant, %ours
  br i1 %claimable, label %check_settled, label %out_ret
check_settled:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %st0 = load i64, ptr %state_p
  %is_never = icmp eq i64 %st0, 2
  %settled = and i1 %ours, %is_never
  br i1 %settled, label %out_ret, label %check_tired
check_tired:
  %recs_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 3
  %recs = load i64, ptr %recs_p
  %tired = icmp uge i64 %recs, 16
  br i1 %tired, label %mark_never, label %claim
claim:
  store i64 %site, ptr %row
  store i64 0, ptr %state_p
  %recs1 = add i64 %recs, 1
  store i64 %recs1, ptr %recs_p
  br label %walk
walk:
  %pc = phi i64 [ %site, %claim ], [ %ra, %stepped ]
  %sp = phi i64 [ %sp0, %claim ], [ %cfa, %stepped ]
  %i = phi i64 [ 0, %claim ], [ %i1, %stepped ]
  %deep = icmp uge i64 %i, 8
  br i1 %deep, label %mark_never, label %find
find:
  %pcm1 = sub i64 %pc, 1
  %pc_ptr = inttoptr i64 %pcm1 to ptr
  %fde = call ptr @_Unwind_Find_FDE(ptr %pc_ptr, ptr %bases)
  %nofde = icmp eq ptr %fde, null
  br i1 %nofde, label %mark_never, label %fde_head
fde_head:
  %flen32 = load i32, ptr %fde, align 1
  %fhuge = icmp eq i32 %flen32, -1
  br i1 %fhuge, label %mark_never, label %fde_head2
fde_head2:
  %flen = zext i32 %flen32 to i64
  %fde_i = ptrtoint ptr %fde to i64
  %fbody = add i64 %fde_i, 4
  %fend_i = add i64 %fbody, %flen
  %dp = getelementptr i8, ptr %fde, i64 4
  %delta32 = load i32, ptr %dp, align 1
  %isc = icmp eq i32 %delta32, 0
  br i1 %isc, label %mark_never, label %fde_head3
fde_head3:
  %delta = zext i32 %delta32 to i64
  %cie_i = sub i64 %fbody, %delta
  %cie = inttoptr i64 %cie_i to ptr
  %cst = call i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta)
  %cbad = icmp ne i64 %cst, 0
  br i1 %cbad, label %mark_never, label %fde_fields
fde_fields:
  %pcb_p = getelementptr i8, ptr %fde, i64 8
  store ptr %pcb_p, ptr %cur
  %enc_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  %fenc = load i64, ptr %enc_p
  %pcb = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %fenc)
  %pcb0 = icmp eq i64 %pcb, 0
  br i1 %pcb0, label %mark_never, label %fde_range
fde_range:
  %low = and i64 %fenc, 15
  switch i64 %low, label %mark_never [
    i64 0, label %r8
    i64 4, label %r8
    i64 12, label %r8
    i64 3, label %r4
    i64 11, label %r4
  ]
r4:
  %rp4 = load ptr, ptr %cur
  %rv4 = load i32, ptr %rp4, align 1
  %range4 = zext i32 %rv4 to i64
  %rp4n = getelementptr i8, ptr %rp4, i64 4
  store ptr %rp4n, ptr %cur
  br label %ranged
r8:
  %rp8 = load ptr, ptr %cur
  %range8 = load i64, ptr %rp8, align 1
  %rp8n = getelementptr i8, ptr %rp8, i64 8
  store ptr %rp8n, ptr %cur
  br label %ranged
ranged:
  %range = phi i64 [ %range4, %r4 ], [ %range8, %r8 ]
  %hz_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  %hz = load i64, ptr %hz_p
  %skipaug = icmp ne i64 %hz, 0
  br i1 %skipaug, label %fde_aug, label %fde_instr
fde_aug:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ap0 = load ptr, ptr %cur
  %ap1 = getelementptr i8, ptr %ap0, i64 %alen
  store ptr %ap1, ptr %cur
  br label %fde_instr
fde_instr:
  %fi = load ptr, ptr %cur
  %fe = inttoptr i64 %fend_i to ptr
  %ci_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  %ci_i = load i64, ptr %ci_p
  %ci = inttoptr i64 %ci_i to ptr
  %ce_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  %ce_i = load i64, ptr %ce_p
  %ce = inttoptr i64 %ce_i to ptr
  %ca_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  %ca = load i64, ptr %ca_p
  %da_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  %da = load i64, ptr %da_p
  %rel = sub i64 %pcm1, %pcb
  %inside = icmp ult i64 %rel, %range
  br i1 %inside, label %pers_gate, label %mark_never
pers_gate:
  %pp = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  %pers = load i64, ptr %pp
  %plain = icmp eq i64 %pers, 0
  br i1 %plain, label %step_frame, label %pers_check
pers_check:
  %ours_pers = ptrtoint ptr @__ada_personality to i64
  %match = icmp eq i64 %pers, %ours_pers
  br i1 %match, label %pad_probe, label %mark_never
pad_probe:
  %key = sub i64 %pc, 1
  %kh = lshr i64 %key, 4
  %kidx = and i64 %kh, 127
  %lrow = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %kidx
  %ltag = load i64, ptr %lrow
  %lknown = icmp eq i64 %ltag, %key
  br i1 %lknown, label %pad_read, label %out_ret
pad_read:
  %lpad_p = getelementptr { i64, i64 }, ptr %lrow, i64 0, i32 1
  %lpad = load i64, ptr %lpad_p
  %passes = icmp eq i64 %lpad, 0
  br i1 %passes, label %step_frame, label %handler
handler:
  %hs = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 0, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 1, ptr %out)
  %hbad = icmp ne i64 %hs, 0
  br i1 %hbad, label %mark_never, label %learned
learned:
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  store i64 %lpad, ptr %pad_p
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  store i64 %i, ptr %nf_p
  store i64 1, ptr %state_p
  br label %out_ret
step_frame:
  %ss = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 %pcm1, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 0, ptr %out)
  %sbad = icmp ne i64 %ss, 0
  br i1 %sbad, label %mark_never, label %geom
geom:
  %k_p = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  %k = load i64, ptr %k_p
  %kz = icmp eq i64 %k, 0
  br i1 %kz, label %mark_never, label %geom2
geom2:
  %kmis = and i64 %k, 7
  %kbad = icmp ne i64 %kmis, 0
  br i1 %kbad, label %mark_never, label %geom3
geom3:
  %ktoobig = icmp ugt i64 %k, 1048576
  br i1 %ktoobig, label %mark_never, label %geom4
geom4:
  %cfa = add i64 %sp, %k
  %rao_p = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa, %rao
  %ra_ptr2 = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr2
  %ra0 = icmp eq i64 %ra, 0
  br i1 %ra0, label %mark_never, label %save_rec
save_rec:
  %rec0 = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  store i64 %ra, ptr %rec0
  br label %copy
copy:
  %cx = phi i64 [ 1, %save_rec ], [ %cx_n, %copy_body ]
  %cdone = icmp ugt i64 %cx, 9
  br i1 %cdone, label %stepped, label %copy_body
copy_body:
  %src = getelementptr [10 x i64], ptr %out, i64 0, i64 %cx
  %sv = load i64, ptr %src
  %dst = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %cx
  store i64 %sv, ptr %dst
  %cx_n = add i64 %cx, 1
  br label %copy
stepped:
  %i1 = add i64 %i, 1
  br label %walk
mark_never:
  store i64 %site, ptr %row
  store i64 2, ptr %state_p
  br label %out_ret
out_ret:
  ret void
}
@.occurrence.bare = linkonce_odr constant [6 x i8] c"%s%s\0A\00", align 2
@.occurrence.inline = linkonce_odr constant [13 x i8] c"%s%s : %.*s\0A\00", align 2
@.occurrence.block = linkonce_odr constant [10 x i8] c"%s%s\0A%.*s\00", align 2
@.occurrence.unhandled = linkonce_odr constant [22 x i8] c"Unhandled exception: \00", align 2
define linkonce_odr ptr @__ada_occurrence_format(ptr %text, i64 %length) nounwind {
entry:
  %bare = icmp slt i64 %length, 1
  br i1 %bare, label %named, label %shaped
named:
  ret ptr @.occurrence.bare
shaped:
  %last_at = sub i64 %length, 1
  %last_p = getelementptr i8, ptr %text, i64 %last_at
  %last = load i8, ptr %last_p
  %block = icmp eq i8 %last, 10
  %format = select i1 %block, ptr @.occurrence.block, ptr @.occurrence.inline
  ret ptr %format
}

; ---- Protected objects (RM 9.4/9.5): one lock word per object, a
;      shared read lock for functions, one arrival-ordered entry queue
;      and a static per-type table of barrier/body pairs
define linkonce_odr void @__ada_prot_init(ptr %po, ptr %frame, ptr %table) nounwind {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  store i32 0, ptr %lw
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  store i32 0, ptr %lp
  %sp = getelementptr i8, ptr %po, i64 8  ; Protected_Header.OBJECT
  store ptr %po, ptr %sp
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  store ptr %frame, ptr %fp
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  store ptr %table, ptr %tp
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  store ptr null, ptr %qp
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  store i8 0, ptr %dp
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"


@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr})
declare void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651), ptr nonnull, ptr nonnull readonly dereferenceable(1))
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651))
declare i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651))
declare i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651))
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))
declare ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__set_context_s2828936454(ptr nonnull dereferenceable(1651), ptr nonnull readonly dereferenceable(159))
declare void @sparrow__http__requests__load_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__load_head_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__set_cookie_s2218535062(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr}, i32, {ptr, ptr}, i8, i8, i8)
declare void @sparrow__http__responses__send_s3223637838(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__begin_content_s3038229358(ptr nonnull dereferenceable(51), i16, {ptr, ptr})
declare void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__send_bytes_s2501522866(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__fail_s3285478788(ptr nonnull dereferenceable(51), i16)
declare void @sparrow__http__responses__redirect_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__clear_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__free_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__write_head_s4104401671(ptr nonnull readonly dereferenceable(51), ptr nonnull dereferenceable(21), i64, i8)
declare {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__image_s3903280918(i64)
declare {ptr, ptr} @sparrow__strings__image_s4000210170(i32)
declare i64 @sparrow__strings__value_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64)
declare {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64, i32)
declare i8 @sparrow__strings__to_lower_s3252237061(i8)
declare i8 @sparrow__strings__to_upper_s3252237061(i8)
declare {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_upper_s2511072277({ptr, ptr})
declare i32 @sparrow__strings__index_s3792999481({ptr, ptr}, {ptr, ptr}, i8)
declare i32 @sparrow__strings__index_s4229855066({ptr, ptr}, {ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__index_s2386504720({ptr, ptr}, i8, i8)
declare i32 @sparrow__strings__count_s3374516824({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr}, i32, i8)
declare {ptr, ptr} @sparrow__strings__tail_s2408407475({ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__hash_s2236311633({ptr, ptr})
declare i32 @sparrow__strings__hash_case_insensitive_s2236311633({ptr, ptr})
declare i8 @sparrow__strings__equal_case_insensitive_s3429916118({ptr, ptr}, {ptr, ptr})
@sparrow__strings__null_str_unbound = external global ptr
declare ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr nonnull readonly dereferenceable(24))
declare i32 @sparrow__strings__length_s4131204560(ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings__element_s3832266087(ptr nonnull readonly dereferenceable(24), i32)
declare {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr nonnull readonly dereferenceable(24), i32, i32)
declare i32 @sparrow__strings__index_s3788277989(ptr nonnull readonly dereferenceable(24), {ptr, ptr}, i32)
declare ptr @sparrow__strings___26_s2719742189(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s2497048015(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare ptr @sparrow__strings___26_s3641713379({ptr, ptr}, ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s3229269726(ptr nonnull readonly dereferenceable(24), i8)
declare i8 @sparrow__strings___3d_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings___3d_s3858517824(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare i8 @sparrow__strings___3c_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__append_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__append_s3950783022(ptr nonnull dereferenceable(24), i8)
declare void @sparrow__strings__append_s2483277851(ptr nonnull dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__set_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__replace_element_s3385204551(ptr nonnull dereferenceable(24), i32, i8)
declare void @sparrow__strings__delete_s3761450613(ptr nonnull dereferenceable(24), i32, i32)
declare void @sparrow__strings__insert_s2831483686(ptr nonnull dereferenceable(24), i32, {ptr, ptr})
declare i32 @sparrow__strings__hash_s2897655487(ptr nonnull readonly dereferenceable(24))


; ============================================================
; FUNCTION Listed
  ; [sparrow-http-cors.adb:8:4]
; ============================================================
define i8 @sparrow__http__cors__listed_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %origin_s12480 = alloca {ptr, ptr}
  %allowed_s12481 = alloca {ptr, ptr}
  %start_s12482 = alloca i32
  %t61 = alloca i1  ; whether the elements agree
  %index_s12483 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t190 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2, label %L1, !prof !1  ; stack extent probe
L1:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2
L2:
  store {ptr, ptr} %p0, ptr %origin_s12480
  store {ptr, ptr} %p1, ptr %allowed_s12481
  ; [sparrow-http-cors.adb:9:7]
  ; VAR Start : i32
  %t6 = load {ptr, ptr}, ptr %allowed_s12481
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12482
  ; [sparrow-http-cors.adb:11:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %origin_s12480
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.13 = getelementptr inbounds i32, ptr %a.bounds.12, i32 0
  %a1.first.14 = load i32, ptr %a1.first.addr.13
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first.14 to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = add i32 0, 0
  %t25 = sext i32 %t23 to i64
  %t24 = icmp eq i64 %t22, %t25
  %t26 = zext i1 %t24 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-cors.adb:12:10]
  ; RETURN from Listed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0

  ; -- ELSIF #1
  ; [sparrow-http-cors.adb:13:7]
L5:
  %t29 = load {ptr, ptr}, ptr %allowed_s12481
  %t30 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds.33 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = sext i32 %a1.first.35 to i64
  %t39 = sext i32 %a1.last.37 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %a.bounds.44 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = sext i32 %a1.first.46 to i64
  %t50 = sext i32 %a1.last.48 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = icmp eq i64 %t43, %t54
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %a.data.57 = extractvalue {ptr, ptr} %fat, 0
  %t58 = icmp eq i64 %t43, 0
  %t59 = icmp eq i64 %t54, 0
  %t60 = and i1 %t58, %t59
  store i1 %t55, ptr %t61
  br i1 %t55, label %L6, label %L7
L6:
  %t62 = call i32 @memcmp (ptr %a.data, ptr %a.data.57, i64 %t43)
  %t63 = icmp eq i32 %t62, 0
  store i1 %t63, ptr %t61
  br label %L7
L7:
  %t64 = load i1, ptr %t61
  %t65 = or i1 %t60, %t64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L8, label %L9  ; ELSIF cond
L8:
  ; [sparrow-http-cors.adb:14:10]
  ; RETURN from Listed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L9:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-http-cors.adb:16:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t70 = load {ptr, ptr}, ptr %allowed_s12481
  %a.bounds.71 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %t75 = load {ptr, ptr}, ptr %allowed_s12481
  %a.bounds.76 = extractvalue {ptr, ptr} %t75, 1
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = add i32 0, 1
  %t81 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.78, i32 %t79)
  %t82 = extractvalue {i32, i1} %t81, 0
  %t83 = extractvalue {i32, i1} %t81, 1
  br i1 %t83, label %L10, label %L11, !prof !0
L10:
  br label %L12
L12:
  %t84 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t84)  ; arithmetic overflow
  unreachable
L11:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.73, %t82
  br i1 %Index.range.null, label %L16, label %L13, !prof !5  ; -> loop.exit / loop.init
L13:
  store i32 %a1.first.73, ptr %index_s12483
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L14
L14:
  %t87 = load i32, ptr %index_s12483
  ; [sparrow-http-cors.adb:17:10]
  ; IF statement
  ; -- evaluate condition
  %t88 = load i32, ptr %index_s12483
  %t90 = load {ptr, ptr}, ptr %allowed_s12481
  %a.bounds.91 = extractvalue {ptr, ptr} %t90, 1
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = icmp sgt i32 %t88, %a1.last.93
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br label %Lorelse_check20
Lorelse_check20:
  br i1 %t96, label %Lorelse_done19, label %Lorelse_right18
Lorelse_right18:
  ; apply Allowed (symbol)
  %t97 = load {ptr, ptr}, ptr %allowed_s12481
  %a.data.98 = extractvalue {ptr, ptr} %t97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = load i32, ptr %index_s12483
  %a.last = sext i32 %t104 to i64
  %t106 = sext i32 %a1.first.101 to i64
  %t107 = sext i32 %a1.last.103 to i64
  %index.offset = sub i64 %a.last, %t106  ; index - first
  %t109 = sub i64 %t107, %t106
  %t110 = add i64 %t109, 1
  %t111 = icmp slt i64 %t110, 1
  %index.room = select i1 %t111, i64 0, i64 %t110  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L21, label %L22, !prof !0
L21:
  br label %L12  ; index check failed
L22:
  %t114 = sext i32 %t104 to i64
  %t115 = sext i32 %a1.first.101 to i64
  %elt.offset = sub nsw i64 %t114, %t115  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.98, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t119 = add i8 0, 32
  %t120 = icmp eq i8 %a.elt, %t119
  %t121 = zext i1 %t120 to i8
  %t122 = icmp ne i8 %t121, 0
  br label %Lorelse_merge23
Lorelse_merge23:
  br label %Lorelse_done19
Lorelse_done19:
  %t123 = phi i1 [ true, %Lorelse_check20 ], [ %t122, %Lorelse_merge23 ]
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br i1 %t125, label %L24, label %L25  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L24:
  ; [sparrow-http-cors.adb:18:13]
  ; IF statement
  ; -- evaluate condition
  %t126 = load i32, ptr %index_s12483
  %t127 = load i32, ptr %start_s12482
  %t128 = icmp sgt i32 %t126, %t127
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br label %Landthen_check29
Landthen_check29:
  br i1 %t130, label %Landthen_right27, label %Landthen_done28
Landthen_right27:
  ; apply Allowed (symbol)
  %t131 = load {ptr, ptr}, ptr %allowed_s12481
  %a.data.132 = extractvalue {ptr, ptr} %t131, 0
  %a.bounds.133 = extractvalue {ptr, ptr} %t131, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %t138 = load i32, ptr %start_s12482
  %t139 = load i32, ptr %index_s12483
  %t140 = add i32 0, 1
  %t142 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t139, i32 %t140)
  %t143 = extractvalue {i32, i1} %t142, 0
  %t144 = extractvalue {i32, i1} %t142, 1
  br i1 %t144, label %L30, label %L31, !prof !0
L30:
  br label %L12  ; arithmetic overflow
L31:
  %t145 = icmp slt i32 %t138, %a1.first.135
  %t146 = icmp sgt i32 %t138, %a1.last.137
  %t147 = or i1 %t145, %t146
  %t148 = icmp slt i32 %t143, %a1.first.135
  %t149 = or i1 %t147, %t148
  %t150 = icmp sgt i32 %t143, %a1.last.137
  %t151 = or i1 %t149, %t150
  %t152 = icmp sle i32 %t138, %t143
  %t153 = and i1 %t151, %t152
  br i1 %t153, label %L32, label %L33, !prof !0
L32:
  br label %L12  ; slice bound outside array
L33:
  %t154 = sub i32 %t138, %a1.first.135
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.132, i32 %t154  ; &A (slice'FIRST)
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t138, ptr %a1.first.addr.157
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t143, ptr %a1.last.addr.158
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr %a.bounds.slot, 1
  %t161 = load {ptr, ptr}, ptr %origin_s12480
  %a.bounds.162 = extractvalue {ptr, ptr} %fat.160, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %t167 = sext i32 %a1.first.164 to i64
  %t168 = sext i32 %a1.last.166 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %a.bounds.173 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = sext i32 %a1.first.175 to i64
  %t179 = sext i32 %a1.last.177 to i64
  %t180 = sub i64 %t179, %t178
  %t181 = add i64 %t180, 1
  %t182 = icmp sgt i64 %t178, %t179
  %t183 = select i1 %t182, i64 0, i64 %t181
  %t184 = icmp eq i64 %t172, %t183
  %a.data.185 = extractvalue {ptr, ptr} %fat.160, 0
  %a.data.186 = extractvalue {ptr, ptr} %t161, 0
  %t187 = icmp eq i64 %t172, 0
  %t188 = icmp eq i64 %t183, 0
  %t189 = and i1 %t187, %t188
  store i1 %t184, ptr %t190
  br i1 %t184, label %L34, label %L35
L34:
  %t191 = call i32 @memcmp (ptr %a.data.185, ptr %a.data.186, i64 %t172)
  %t192 = icmp eq i32 %t191, 0
  store i1 %t192, ptr %t190
  br label %L35
L35:
  %t193 = load i1, ptr %t190
  %t194 = or i1 %t189, %t193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br label %Landthen_merge36
Landthen_merge36:
  br label %Landthen_done28
Landthen_done28:
  %t197 = phi i1 [ false, %Landthen_check29 ], [ %t196, %Landthen_merge36 ]
  %t198 = zext i1 %t197 to i8
  %t199 = icmp ne i8 %t198, 0
  br i1 %t199, label %L37, label %L38  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L37:
  ; [sparrow-http-cors.adb:19:16]
  ; RETURN from Listed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L38:
  br label %L26
  ; -- END IF
L26:
  ; [sparrow-http-cors.adb:21:13]
  ; ASSIGN Start :=
  %t201 = load i32, ptr %index_s12483
  %t202 = add i32 0, 1
  %t204 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t201, i32 %t202)
  %t205 = extractvalue {i32, i1} %t204, 0
  %t206 = extractvalue {i32, i1} %t204, 1
  br i1 %t206, label %L39, label %L40, !prof !0
L39:
  br label %L12  ; arithmetic overflow
L40:
  %t210 = icmp sge i32 %t205, 1
  %t211 = icmp sle i32 %t205, 2147483647
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L42, label %L41, !prof !1
L41:
  br label %L12  ; bound check
L42:
  store i32 %t205, ptr %start_s12482  ; assignment
  br label %L17
L25:
  br label %L17
  ; -- END IF
L17:
  br label %L15
L15:
  %Index.at.last = icmp eq i32 %t87, %t82
  br i1 %Index.at.last, label %L16, label %L43  ; -> loop.exit / loop.inc
L43:
  %t214 = add nsw i32 %t87, 1
  store i32 %t214, ptr %index_s12483
  br label %L14
L16:
  ; [sparrow-http-cors.adb:24:7]
  ; RETURN from Listed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; FUNCTION Allow
  ; [sparrow-http-cors.adb:27:4]
; ============================================================
define ptr @sparrow__http__cors__allow_s3097369407({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i8 %p4, i32 %p5) {
entry:
  %origins_s12484 = alloca {ptr, ptr}
  %methods_s12485 = alloca {ptr, ptr}
  %headers_s12486 = alloca {ptr, ptr}
  %exposed_s12487 = alloca {ptr, ptr}
  %credentials_s12488 = alloca i8
  %max_age_s12489 = alloca i32
  %t39 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L45, label %L44, !prof !1  ; stack extent probe
L44:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L45
L45:
  store {ptr, ptr} %p0, ptr %origins_s12484
  store {ptr, ptr} %p1, ptr %methods_s12485
  store {ptr, ptr} %p2, ptr %headers_s12486
  store {ptr, ptr} %p3, ptr %exposed_s12487
  store i8 %p4, ptr %credentials_s12488
  store i32 %p5, ptr %max_age_s12489
  ; [sparrow-http-cors.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %credentials_s12488
  %t6 = icmp ne i8 %t5, 0
  br label %Landthen_check49
Landthen_check49:
  br i1 %t6, label %Landthen_right47, label %Landthen_done48
Landthen_right47:
  %t7 = load {ptr, ptr}, ptr %origins_s12484
  %t8 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = sext i32 %a1.first to i64
  %t17 = sext i32 %a1.last to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %a.bounds.22 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = sext i32 %a1.first.24 to i64
  %t28 = sext i32 %a1.last.26 to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = icmp eq i64 %t21, %t32
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.data.35 = extractvalue {ptr, ptr} %fat, 0
  %t36 = icmp eq i64 %t21, 0
  %t37 = icmp eq i64 %t32, 0
  %t38 = and i1 %t36, %t37
  store i1 %t33, ptr %t39
  br i1 %t33, label %L50, label %L51
L50:
  %t40 = call i32 @memcmp (ptr %a.data, ptr %a.data.35, i64 %t21)
  %t41 = icmp eq i32 %t40, 0
  store i1 %t41, ptr %t39
  br label %L51
L51:
  %t42 = load i1, ptr %t39
  %t43 = or i1 %t38, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_merge52
Landthen_merge52:
  br label %Landthen_done48
Landthen_done48:
  %t46 = phi i1 [ false, %Landthen_check49 ], [ %t45, %Landthen_merge52 ]
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L53, label %L54  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L53:
  ; [sparrow-http-cors.adb:36:10]
  ; RAISE program_error
  %t49 = getelementptr [52 x i8], ptr @.str3, i64 0, i64 0
  store ptr %t49, ptr @__pending_detail  ; the next raise's message
  %t50 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t50)  ; raise statement
  unreachable
L54:
  br label %L46
  ; -- END IF
L46:
  ; [sparrow-http-cors.adb:38:7]
  ; RETURN from Allow
  %t51 = call ptr @__ada_sec_stack_alloc(i64 69)  ; the result, built where it is returned
  %t52 = getelementptr i8, ptr %t51, i64 0  ; field
  %t53 = load {ptr, ptr}, ptr %origins_s12484
  %a.bounds.54 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = icmp sgt i32 %a1.first.56, %a1.last.58
  br i1 %t59, label %L55, label %L56
L56:
  %t62 = icmp sge i32 %a1.first.56, 1
  %t63 = icmp sle i32 %a1.first.56, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L58, label %L57, !prof !1
L57:
  br label %L59
L59:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; bound check
  unreachable
L58:
  %t68 = icmp sge i32 %a1.last.58, 1
  %t69 = icmp sle i32 %a1.last.58, 2147483647
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L61, label %L60, !prof !1
L60:
  br label %L59  ; bound check
L61:
  br label %L55
L55:
  %t71 = sext i32 %a1.first.56 to i64
  %t72 = sext i32 %a1.last.58 to i64
  %t73 = sub i64 %t72, %t71
  %t74 = add i64 %t73, 1
  %t75 = icmp sgt i64 %t71, %t72
  %t76 = select i1 %t75, i64 0, i64 %t74
  %a.data.77 = extractvalue {ptr, ptr} %t53, 0
  %t78 = add i64 %t76, 8  ; the bounds lead the elements
  %t79 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t78)  ; collection pool
  %t80 = getelementptr i8, ptr %t79, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t80, ptr %a.data.77, i64 %t76, i1 false)
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %t79, i32 0
  store i32 %a1.first.56, ptr %a1.first.addr.81
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %t79, i32 1
  store i32 %a1.last.58, ptr %a1.last.addr.82
  %fat.data.83 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.84 = insertvalue {ptr, ptr} %fat.data.83, ptr %t79, 1
  store {ptr, ptr} %fat.84, ptr %t52
  %t85 = getelementptr i8, ptr %t51, i64 16  ; field
  %t86 = load {ptr, ptr}, ptr %methods_s12485
  %a.bounds.87 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t92 = icmp sgt i32 %a1.first.89, %a1.last.91
  br i1 %t92, label %L62, label %L63
L63:
  %t95 = icmp sge i32 %a1.first.89, 1
  %t96 = icmp sle i32 %a1.first.89, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L65, label %L64, !prof !1
L64:
  br label %L59  ; bound check
L65:
  %t100 = icmp sge i32 %a1.last.91, 1
  %t101 = icmp sle i32 %a1.last.91, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L67, label %L66, !prof !1
L66:
  br label %L59  ; bound check
L67:
  br label %L62
L62:
  %t103 = sext i32 %a1.first.89 to i64
  %t104 = sext i32 %a1.last.91 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %a.data.109 = extractvalue {ptr, ptr} %t86, 0
  %t110 = add i64 %t108, 8  ; the bounds lead the elements
  %t111 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t110)  ; collection pool
  %t112 = getelementptr i8, ptr %t111, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.109, i64 %t108, i1 false)
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %t111, i32 0
  store i32 %a1.first.89, ptr %a1.first.addr.113
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %t111, i32 1
  store i32 %a1.last.91, ptr %a1.last.addr.114
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t112, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr %t111, 1
  store {ptr, ptr} %fat.116, ptr %t85
  %t117 = getelementptr i8, ptr %t51, i64 32  ; field
  %t118 = load {ptr, ptr}, ptr %headers_s12486
  %a.bounds.119 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = icmp sgt i32 %a1.first.121, %a1.last.123
  br i1 %t124, label %L68, label %L69
L69:
  %t127 = icmp sge i32 %a1.first.121, 1
  %t128 = icmp sle i32 %a1.first.121, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L71, label %L70, !prof !1
L70:
  br label %L59  ; bound check
L71:
  %t132 = icmp sge i32 %a1.last.123, 1
  %t133 = icmp sle i32 %a1.last.123, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L73, label %L72, !prof !1
L72:
  br label %L59  ; bound check
L73:
  br label %L68
L68:
  %t135 = sext i32 %a1.first.121 to i64
  %t136 = sext i32 %a1.last.123 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %a.data.141 = extractvalue {ptr, ptr} %t118, 0
  %t142 = add i64 %t140, 8  ; the bounds lead the elements
  %t143 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t142)  ; collection pool
  %t144 = getelementptr i8, ptr %t143, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.141, i64 %t140, i1 false)
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %t143, i32 0
  store i32 %a1.first.121, ptr %a1.first.addr.145
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %t143, i32 1
  store i32 %a1.last.123, ptr %a1.last.addr.146
  %fat.data.147 = insertvalue {ptr, ptr} undef, ptr %t144, 0
  %fat.148 = insertvalue {ptr, ptr} %fat.data.147, ptr %t143, 1
  store {ptr, ptr} %fat.148, ptr %t117
  %t149 = getelementptr i8, ptr %t51, i64 48  ; field
  %t150 = load {ptr, ptr}, ptr %exposed_s12487
  %a.bounds.151 = extractvalue {ptr, ptr} %t150, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp sgt i32 %a1.first.153, %a1.last.155
  br i1 %t156, label %L74, label %L75
L75:
  %t159 = icmp sge i32 %a1.first.153, 1
  %t160 = icmp sle i32 %a1.first.153, 2147483647
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L77, label %L76, !prof !1
L76:
  br label %L59  ; bound check
L77:
  %t164 = icmp sge i32 %a1.last.155, 1
  %t165 = icmp sle i32 %a1.last.155, 2147483647
  %t166 = and i1 %t164, %t165
  br i1 %t166, label %L79, label %L78, !prof !1
L78:
  br label %L59  ; bound check
L79:
  br label %L74
L74:
  %t167 = sext i32 %a1.first.153 to i64
  %t168 = sext i32 %a1.last.155 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %a.data.173 = extractvalue {ptr, ptr} %t150, 0
  %t174 = add i64 %t172, 8  ; the bounds lead the elements
  %t175 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t174)  ; collection pool
  %t176 = getelementptr i8, ptr %t175, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t176, ptr %a.data.173, i64 %t172, i1 false)
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %t175, i32 0
  store i32 %a1.first.153, ptr %a1.first.addr.177
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %t175, i32 1
  store i32 %a1.last.155, ptr %a1.last.addr.178
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr %t175, 1
  store {ptr, ptr} %fat.180, ptr %t149
  %t181 = getelementptr i8, ptr %t51, i64 64  ; field
  %t182 = load i8, ptr %credentials_s12488
  store i8 %t182, ptr %t181
  %t183 = getelementptr i8, ptr %t51, i64 65  ; field
  %t184 = load i32, ptr %max_age_s12489
  store i32 %t184, ptr %t183
  ret ptr %t51
}


; ============================================================
; PROCEDURE Apply
  ; [sparrow-http-cors.adb:46:4]
; ============================================================
define void @sparrow__http__cors__apply_s2990741513(ptr nonnull readonly nocapture dereferenceable(69) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %origin_s12493 = alloca {ptr, ptr}
  %t74 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L81, label %L80, !prof !1  ; stack extent probe
L80:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L81
L81:
  %this_s12490 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12491 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12492 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-cors.adb:47:7]
  ; CONST Origin : {ptr, ptr}
  ; apply Header (function)
  %t8 = getelementptr [6 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %t11 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12491, {ptr, ptr} %fat)
  store {ptr, ptr} %t11, ptr %origin_s12493  ; the object IS the result
  ; [sparrow-http-cors.adb:49:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t13 = getelementptr [4 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd4, 1
  %t16 = getelementptr [6 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd5, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12492, {ptr, ptr} %fat.15, {ptr, ptr} %fat.18)
  ; [sparrow-http-cors.adb:50:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Listed (function)
  %t19 = load {ptr, ptr}, ptr %origin_s12493
  %t21 = getelementptr i8, ptr %this_s12490, i64 0  ; field
  %t22 = load {ptr, ptr}, ptr %t21  ; .Origins
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L83, label %L84, !prof !0
L83:
  br label %L85
L85:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; access check (null dereference)
  unreachable
L84:
  %t27 = call i8 @sparrow__http__cors__listed_s3429916118({ptr, ptr} %t19, {ptr, ptr} %t22)
  %t29 = icmp ne i8 %t27, 0
  %t30 = xor i1 %t29, 1
  %t28 = zext i1 %t30 to i8
  %t31 = icmp ne i8 %t28, 0
  br i1 %t31, label %L86, label %L87  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L86:
  ; [sparrow-http-cors.adb:51:10]
  ; RETURN from Apply
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L87:
  br label %L82
  ; -- END IF
L82:
  ; [sparrow-http-cors.adb:53:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t34 = getelementptr [27 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.35 = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat.36 = insertvalue {ptr, ptr} %fat.data.35, ptr @.bnd6, 1
  ; [sparrow-http-cors.adb:54:30]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t38 = getelementptr i8, ptr %this_s12490, i64 0  ; field
  %t39 = load {ptr, ptr}, ptr %t38  ; .Origins
  %a.data.41 = extractvalue {ptr, ptr} %t39, 0
  %t42 = icmp eq ptr %a.data.41, null
  br i1 %t42, label %L89, label %L90, !prof !0
L89:
  br label %L85  ; access check (null dereference)
L90:
  %t43 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr @.bnd7, 1
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t51 = sext i32 %a1.first to i64
  %t52 = sext i32 %a1.last to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %a.bounds.57 = extractvalue {ptr, ptr} %fat.45, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = sext i32 %a1.first.59 to i64
  %t63 = sext i32 %a1.last.61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = icmp eq i64 %t56, %t67
  %a.data.69 = extractvalue {ptr, ptr} %t39, 0
  %a.data.70 = extractvalue {ptr, ptr} %fat.45, 0
  %t71 = icmp eq i64 %t56, 0
  %t72 = icmp eq i64 %t67, 0
  %t73 = and i1 %t71, %t72
  store i1 %t68, ptr %t74
  br i1 %t68, label %L91, label %L92
L91:
  %t75 = call i32 @memcmp (ptr %a.data.69, ptr %a.data.70, i64 %t56)
  %t76 = icmp eq i32 %t75, 0
  store i1 %t76, ptr %t74
  br label %L92
L92:
  %t77 = load i1, ptr %t74
  %t78 = or i1 %t73, %t77
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br label %Landthen_check95
Landthen_check95:
  br i1 %t80, label %Landthen_right93, label %Landthen_done94
Landthen_right93:
  %t82 = getelementptr i8, ptr %this_s12490, i64 64  ; field
  %t83 = load i8, ptr %t82  ; .Credentials
  %t85 = icmp ne i8 %t83, 0
  %t86 = xor i1 %t85, 1
  %t84 = zext i1 %t86 to i8
  %t87 = icmp ne i8 %t84, 0
  br label %Landthen_merge96
Landthen_merge96:
  br label %Landthen_done94
Landthen_done94:
  %t88 = phi i1 [ false, %Landthen_check95 ], [ %t87, %Landthen_merge96 ]
  %t89 = zext i1 %t88 to i8
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L97, label %L98  ; IF expression condition
L97:
  %t91 = getelementptr [1 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd8, 1
  br label %L99
L99:
  br label %L88
L98:
  %t94 = load {ptr, ptr}, ptr %origin_s12493
  br label %L100
L100:
  br label %L88
L88:
  %t95 = phi {ptr, ptr} [ %fat.93, %L99 ], [ %t94, %L100 ]
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12492, {ptr, ptr} %fat.36, {ptr, ptr} %t95)
  ; [sparrow-http-cors.adb:55:7]
  ; IF statement
  ; -- evaluate condition
  %t97 = getelementptr i8, ptr %this_s12490, i64 64  ; field
  %t98 = load i8, ptr %t97  ; .Credentials
  %t99 = icmp ne i8 %t98, 0
  br i1 %t99, label %L102, label %L103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L102:
  ; [sparrow-http-cors.adb:56:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t101 = getelementptr [32 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd9, 1
  %t104 = getelementptr [4 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.105 = insertvalue {ptr, ptr} undef, ptr %t104, 0
  %fat.106 = insertvalue {ptr, ptr} %fat.data.105, ptr @.bnd10, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12492, {ptr, ptr} %fat.103, {ptr, ptr} %fat.106)
  br label %L101
L103:
  br label %L101
  ; -- END IF
L101:
  ; [sparrow-http-cors.adb:58:7]
  ; IF statement
  ; -- evaluate condition
  %t109 = getelementptr i8, ptr %this_s12490, i64 48  ; field
  %t110 = load {ptr, ptr}, ptr %t109  ; .Exposed
  %a.data.111 = extractvalue {ptr, ptr} %t110, 0
  %t112 = icmp eq ptr %a.data.111, null
  br i1 %t112, label %L105, label %L106, !prof !0
L105:
  br label %L85  ; access-to-object attribute prefix is null
L106:
  %a.bounds.113 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %t118 = sext i32 %a1.first.115 to i64
  %t119 = sext i32 %a1.last.117 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i32 0, 0
  %t126 = sext i32 %t124 to i64
  %t125 = icmp sgt i64 %t123, %t126
  %t127 = zext i1 %t125 to i8
  %t128 = icmp ne i8 %t127, 0
  br i1 %t128, label %L107, label %L108  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L107:
  ; [sparrow-http-cors.adb:59:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t130 = getelementptr [29 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd11, 1
  %t134 = getelementptr i8, ptr %this_s12490, i64 48  ; field
  %t135 = load {ptr, ptr}, ptr %t134  ; .Exposed
  %a.data.137 = extractvalue {ptr, ptr} %t135, 0
  %t138 = icmp eq ptr %a.data.137, null
  br i1 %t138, label %L109, label %L110, !prof !0
L109:
  br label %L85  ; access check (null dereference)
L110:
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12492, {ptr, ptr} %fat.132, {ptr, ptr} %t135)
  br label %L104
L108:
  br label %L104
  ; -- END IF
L104:
  %ss.mark.held.139 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.139)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Answer_Preflight
  ; [sparrow-http-cors.adb:63:4]
; ============================================================
define void @sparrow__http__cors__answer_preflight_s2990741513(ptr nonnull readonly nocapture dereferenceable(69) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L112, label %L111, !prof !1  ; stack extent probe
L111:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L112
L112:
  %rules_s12495 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12496 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12497 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-cors.adb:65:7]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__http__responses__clear_s4078500789(ptr %response_s12497)
  ; [sparrow-http-cors.adb:66:7]
  ; ASSIGN .Status :=
  %t9 = getelementptr i8, ptr %response_s12497, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 204, ptr %t9  ; assignment
  ; [sparrow-http-cors.adb:67:7]
  ; CALL Apply
  ; apply Apply (procedure)
  call void @sparrow__http__cors__apply_s2990741513(ptr %rules_s12495, ptr %request_s12496, ptr %response_s12497)
  ; [sparrow-http-cors.adb:68:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Listed (function)
  ; apply Header (function)
  %t15 = getelementptr [6 x i8], ptr @.str13, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  %t18 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12496, {ptr, ptr} %fat)
  %t20 = getelementptr i8, ptr %rules_s12495, i64 0  ; field
  %t21 = load {ptr, ptr}, ptr %t20  ; .Origins
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %t24 = icmp eq ptr %a.data, null
  br i1 %t24, label %L114, label %L115, !prof !0
L114:
  br label %L116
L116:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; access check (null dereference)
  unreachable
L115:
  %t26 = call i8 @sparrow__http__cors__listed_s3429916118({ptr, ptr} %t18, {ptr, ptr} %t21)
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L117, label %L118  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L117:
  ; [sparrow-http-cors.adb:69:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t29 = getelementptr [28 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd13, 1
  %t33 = getelementptr i8, ptr %rules_s12495, i64 16  ; field
  %t34 = load {ptr, ptr}, ptr %t33  ; .Methods
  %a.data.36 = extractvalue {ptr, ptr} %t34, 0
  %t37 = icmp eq ptr %a.data.36, null
  br i1 %t37, label %L119, label %L120, !prof !0
L119:
  br label %L116  ; access check (null dereference)
L120:
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12497, {ptr, ptr} %fat.31, {ptr, ptr} %t34)
  ; [sparrow-http-cors.adb:70:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t39 = getelementptr [28 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.40 = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat.41 = insertvalue {ptr, ptr} %fat.data.40, ptr @.bnd14, 1
  %t43 = getelementptr i8, ptr %rules_s12495, i64 32  ; field
  %t44 = load {ptr, ptr}, ptr %t43  ; .Headers
  %a.data.46 = extractvalue {ptr, ptr} %t44, 0
  %t47 = icmp eq ptr %a.data.46, null
  br i1 %t47, label %L121, label %L122, !prof !0
L121:
  br label %L116  ; access check (null dereference)
L122:
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12497, {ptr, ptr} %fat.41, {ptr, ptr} %t44)
  ; [sparrow-http-cors.adb:71:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t49 = getelementptr [22 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.50 = insertvalue {ptr, ptr} undef, ptr %t49, 0
  %fat.51 = insertvalue {ptr, ptr} %fat.data.50, ptr @.bnd15, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t53 = getelementptr i8, ptr %rules_s12495, i64 65  ; field
  %t54 = load i32, ptr %t53  ; .Max_Age
  %t55 = sext i32 %t54 to i64
  %t56 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t55)
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12497, {ptr, ptr} %fat.51, {ptr, ptr} %t56)
  br label %L113
L118:
  br label %L113
  ; -- END IF
L113:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Answer_Shared
  ; [sparrow-http-cors.adb:75:4]
; ============================================================
define void @sparrow__http__cors__answer_shared_s3950349968(ptr nonnull readonly nocapture dereferenceable(85) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L124, label %L123, !prof !1  ; stack extent probe
L123:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L124
L124:
  %this_s12499 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12500 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12501 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-cors.adb:77:7]
  %t6 = getelementptr i8, ptr %this_s12499, i64 69  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Action
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L125, label %L126, !prof !0
L125:
  br label %L127
L127:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L126:
  call void %a.data(ptr %a.bounds, ptr %request_s12500, ptr %response_s12501)
  ; [sparrow-http-cors.adb:78:7]
  ; CALL Apply
  ; apply Apply (procedure)
  %t15 = getelementptr i8, ptr %this_s12499, i64 0  ; field
  call void @sparrow__http__cors__apply_s2990741513(ptr %t15, ptr %request_s12500, ptr %response_s12501)
  ret void
}


; ============================================================
; FUNCTION Route
  ; [sparrow-http-routers.adb:24:7]
; ============================================================
define i320 @sparrow__http__cors__preflight_routes__route_s3609084726(ptr nonnull readonly nocapture dereferenceable(69) %p0) {
entry:
  %copy_s12513 = alloca ptr, align 8
  %t9 = alloca [40 x i8]  ; record aggregate
  %this_s12512 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:25:10]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__cors__preflight_routes__ptr_state, i64 69)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %this_s12512, i64 69, i1 false)
  store ptr %t6, ptr %copy_s12513
  ; [sparrow-http-routers.adb:27:10]
  ; RETURN from Route
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 16  ; field
  %t13 = getelementptr i8, ptr @sparrow__http__cors__preflight_routes__run_s3868996537.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t12
  %t16 = getelementptr i8, ptr %t9, i64 32  ; field
  %t18 = load ptr, ptr %copy_s12513
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L130, label %L131, !prof !0
L130:
  br label %L132
L132:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L131:
  %t17 = ptrtoint ptr %t18 to i64  ; 'ADDRESS (component)
  store i64 %t17, ptr %t16
  %t21 = load i320, ptr %t9, align 1  ; the result travels in registers
  ret i320 %t21
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-http-routers.adb:30:7]
; ============================================================
define void @sparrow__http__cors__preflight_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %context_s12514 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L134, label %L133, !prof !1  ; stack extent probe
L133:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L134
L134:
  store i64 %p0, ptr %context_s12514
  %request_s12515 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12516 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:31:10]
  ; CALL Answer
  ; apply Answer (procedure)
  ; apply To_State (function)
  %t5 = load i64, ptr %context_s12514
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L135, label %L136, !prof !0
L135:
  br label %L137
L137:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L136:
  call void @sparrow__http__cors__answer_preflight_s2990741513(ptr %t7, ptr %request_s12515, ptr %response_s12516)
  ret void
}


; Package body elaboration
define void @sparrow__http__cors__preflight_routes___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__cors__preflight_routes__route_s3609084726.elab  ; Route body elaborated
  store i1 true, ptr @sparrow__http__cors__preflight_routes__run_s3868996537.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__http__cors__preflight_routes.elab  ; Preflight_Routes body elaborated
  ret void
}


; ============================================================
; FUNCTION Route
  ; [sparrow-http-routers.adb:24:7]
; ============================================================
define i320 @sparrow__http__cors__shared_routes__route_s3858429241(ptr nonnull readonly nocapture dereferenceable(85) %p0) {
entry:
  %copy_s12528 = alloca ptr, align 8
  %t9 = alloca [40 x i8]  ; record aggregate
  %this_s12527 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:25:10]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__cors__shared_routes__ptr_state, i64 85)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %this_s12527, i64 85, i1 false)
  store ptr %t6, ptr %copy_s12528
  ; [sparrow-http-routers.adb:27:10]
  ; RETURN from Route
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 16  ; field
  %t13 = getelementptr i8, ptr @sparrow__http__cors__shared_routes__run_s3868996537.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t12
  %t16 = getelementptr i8, ptr %t9, i64 32  ; field
  %t18 = load ptr, ptr %copy_s12528
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L142, label %L143, !prof !0
L142:
  br label %L144
L144:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L143:
  %t17 = ptrtoint ptr %t18 to i64  ; 'ADDRESS (component)
  store i64 %t17, ptr %t16
  %t21 = load i320, ptr %t9, align 1  ; the result travels in registers
  ret i320 %t21
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-http-routers.adb:30:7]
; ============================================================
define void @sparrow__http__cors__shared_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %context_s12529 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L146, label %L145, !prof !1  ; stack extent probe
L145:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L146
L146:
  store i64 %p0, ptr %context_s12529
  %request_s12530 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12531 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:31:10]
  ; CALL Answer
  ; apply Answer (procedure)
  ; apply To_State (function)
  %t5 = load i64, ptr %context_s12529
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L147, label %L148, !prof !0
L147:
  br label %L149
L149:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L148:
  call void @sparrow__http__cors__answer_shared_s3950349968(ptr %t7, ptr %request_s12530, ptr %response_s12531)
  ret void
}


; Package body elaboration
define void @sparrow__http__cors__shared_routes___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__cors__shared_routes__route_s3858429241.elab  ; Route body elaborated
  store i1 true, ptr @sparrow__http__cors__shared_routes__run_s3868996537.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__http__cors__shared_routes.elab  ; Shared_Routes body elaborated
  ret void
}


; ============================================================
; FUNCTION Preflight
  ; [sparrow-http-cors.adb:84:4]
; ============================================================
define i320 @sparrow__http__cors__preflight_s3609084726(ptr nonnull readonly nocapture dereferenceable(69) %p0) inlinehint {
entry:
  %t7 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L153, label %L152, !prof !1  ; stack extent probe
L152:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L153
L153:
  %this_s12532 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-cors.adb:84:87]
  ; RETURN from Preflight
  ; apply Route (function)
  %t6 = call i320 @sparrow__http__cors__preflight_routes__route_s3609084726(ptr %this_s12532)
  store i320 %t6, ptr %t7, align 8
  %t8 = load i320, ptr %t7, align 1  ; the result travels in registers
  ret i320 %t8
}


; ============================================================
; FUNCTION Share
  ; [sparrow-http-cors.adb:86:4]
; ============================================================
define i320 @sparrow__http__cors__share_s3241976315(ptr nonnull readonly nocapture dereferenceable(69) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %action_s12534 = alloca {ptr, ptr}
  %t5 = alloca [85 x i8]  ; record aggregate
  %t11 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L155, label %L154, !prof !1  ; stack extent probe
L154:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L155
L155:
  %this_s12533 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %action_s12534
  ; [sparrow-http-cors.adb:87:27]
  ; RETURN from Share
  ; apply Route (function)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr %this_s12533, i64 69, i1 false)
  %t8 = getelementptr i8, ptr %t5, i64 69  ; field
  %t9 = load {ptr, ptr}, ptr %action_s12534
  store {ptr, ptr} %t9, ptr %t8
  %t10 = call i320 @sparrow__http__cors__shared_routes__route_s3858429241(ptr %t5)
  store i320 %t10, ptr %t11, align 8
  %t12 = load i320, ptr %t11, align 1  ; the result travels in registers
  ret i320 %t12
}


; Package body elaboration
define void @sparrow__http__cors___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L157, label %L156, !prof !1  ; stack extent probe
L156:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L157
L157:
  store i1 true, ptr @sparrow__http__cors__listed_s3429916118.elab  ; Listed body elaborated
  store i1 true, ptr @sparrow__http__cors__allow_s3097369407.elab  ; Allow body elaborated
  store i1 true, ptr @sparrow__http__cors__apply_s2990741513.elab  ; Apply body elaborated
  call void @sparrow__http__cors__preflight_routes___elab()  ; nested package body
  call void @sparrow__http__cors__shared_routes___elab()  ; nested package body
  store i1 true, ptr @sparrow__http__cors__preflight_s3609084726.elab  ; Preflight body elaborated
  store i1 true, ptr @sparrow__http__cors__share_s3241976315.elab  ; Share body elaborated
  store i1 true, ptr @sparrow__http__cors.elab  ; Cors body elaborated
  ret void
}


; String constants
@sparrow__http__cors.elab = linkonce_odr global i1 false
@sparrow__http__cors__allow_s3097369407.elab = linkonce_odr global i1 false
@sparrow__http__cors__apply_s2990741513.elab = linkonce_odr global i1 false
@sparrow__http__cors__preflight_s3609084726.elab = linkonce_odr global i1 false
@sparrow__http__cors__share_s3241976315.elab = linkonce_odr global i1 false
@sparrow__http__cors__listed_s3429916118.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [52 x i8] c"CORS: credentials cannot be allowed to every origin\00", align 2
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@.str4 = private unnamed_addr constant [6 x i8] c"Origin", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [6 x i8] c"Origin", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [27 x i8] c"Access-Control-Allow-Origin", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [32 x i8] c"Access-Control-Allow-Credentials", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [4 x i8] c"true", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [29 x i8] c"Access-Control-Expose-Headers", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@sparrow__http__cors__answer_preflight_s2990741513.elab = linkonce_odr global i1 false
@.str13 = private unnamed_addr constant [6 x i8] c"Origin", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [28 x i8] c"Access-Control-Allow-Methods", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [28 x i8] c"Access-Control-Allow-Headers", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [22 x i8] c"Access-Control-Max-Age", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@sparrow__http__cors__answer_shared_s3950349968.elab = linkonce_odr global i1 false
@sparrow__http__cors__preflight_routes__route_s3609084726.elab = linkonce_odr global i1 false
@sparrow__http__cors__preflight_routes__run_s3868996537.elab = linkonce_odr global i1 false
@sparrow__http__cors__preflight_routes.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__cors__preflight_routes__ptr_state = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__cors__preflight_routes__ptr_state
@sparrow__http__cors__shared_routes__route_s3858429241.elab = linkonce_odr global i1 false
@sparrow__http__cors__shared_routes__run_s3868996537.elab = linkonce_odr global i1 false
@sparrow__http__cors__shared_routes.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__cors__shared_routes__ptr_state = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__cors__shared_routes__ptr_state


; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
  ret void
}

  ; [system.ads:4:1]
  ; CONST MIN_INT : i32
  ; [system.ads:4:28]
  ; CONST MAX_INT : i32
  ; [system.ads:5:1]
  ; CONST MAX_DIGITS : i32
  ; [system.ads:5:25]
  ; CONST MAX_MANTISSA : i32
  ; [system.ads:6:1]
  ; CONST FINE_DELTA : double
  ; [system.ads:6:33]
  ; CONST TICK : double
  ; [system.ads:7:1]
  ; CONST STORAGE_UNIT : i32
  ; [system.ads:7:26]
  ; CONST MEMORY_SIZE : i32
  ; [system.ads:8:1]
  ; CONST SYSTEM_NAME : i8
@system__system_name = linkonce_odr global i8 0
  ; [system.ads:10:1]
  ; [system.ads:11:1]
  ; CONST C_LONG_BITS : i32
  ; [system.ads:14:1]
  ; CONST NULL_ADDRESS : i64
; Spec-only package elaboration
define linkonce_odr void @system___elab() nounwind uwtable {
entry:
  ; elaborate SYSTEM_NAME
  store i8 0, ptr @system__system_name
  ret void
}

; Protected type: Exclusive_Lock

; ============================================================
; FUNCTION Cursors_Prohibited
  ; [turboada-runtime-legacy.ada:2563:5]
; ============================================================
; FUNCTION Elements_Prohibited
  ; [turboada-runtime-legacy.ada:2564:5]
; Protected object: Serials
@ada__containers__balanced_trees__serials = linkonce_odr global [56 x i8] zeroinitializer, align 8  ; protected object
; Protected type: Object_Lock

; ============================================================
; FUNCTION New_Lock
  ; [turboada-runtime-legacy.ada:2595:5]
; ============================================================
; FUNCTION Lower
  ; [turboada-runtime-legacy.ada:4768:3]
; ============================================================
; FUNCTION Upper
  ; [turboada-runtime-legacy.ada:4770:3]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4781:5]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4786:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4790:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4794:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4798:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4802:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4807:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4880:5]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4885:5]
; ============================================================
; PROCEDURE Check_Cursors
  ; [turboada-runtime-legacy.ada:4890:5]
; ============================================================
; PROCEDURE Check_Elements
  ; [turboada-runtime-legacy.ada:4891:5]
; Protected body: Serials

; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:4893:7]
; ============================================================
; FUNCTION Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:5]
; ============================================================
; PROCEDURE Admit
  ; [turboada-runtime-legacy.ada:4899:7]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4900:7]
; ============================================================
; PROCEDURE Take
  ; [turboada-runtime-legacy.ada:4905:5]
; ============================================================
; PROCEDURE Drop
  ; [turboada-runtime-legacy.ada:4911:5]
; Package body elaboration
define linkonce_odr void @ada__containers__balanced_trees___elab() nounwind uwtable {
entry:
  store i1 true, ptr @ada__containers__balanced_trees__initialize_s2860078277.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__finalize_s2860078277.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_cursors_s4070302389.elab  ; Check_Cursors body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_elements_s4070302389.elab  ; Check_Elements body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; Next body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__fresh_serial_s2162345698.elab  ; Fresh_Serial body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; Admit body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__guards.elab  ; Guards body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__indefinite.elab  ; Indefinite body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__trees.elab  ; Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__tables.elab  ; Tables body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__maps.elab  ; Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__sets.elab  ; Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_maps.elab  ; Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_sets.elab  ; Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees.elab  ; Balanced_Trees body elaborated
  ret void
}


; Package body elaboration
define linkonce_odr void @ada__containers___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L557, label %L556, !prof !1  ; stack extent probe
L556:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L557
L557:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L559, label %L558, !prof !1
L558:
  br label %L560
L560:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L559:
  %t13 = getelementptr i8, ptr %t5, i64 48  ; Count default
  store i32 %t6, ptr %t13
  store i1 true, ptr @ada__containers__exclusive_lock__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__initialize_s2835775280.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s2835775280.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s4129986124.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s4129986124.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s3476503371.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s3476503371.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__generic_sort.elab  ; Generic_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_array_sort.elab  ; Generic_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_constrained_array_sort.elab  ; Generic_Constrained_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__direct_storage.elab  ; Direct_Storage body elaborated
  store i1 true, ptr @ada__containers__indirect_storage.elab  ; Indirect_Storage body elaborated
  call void @ada__containers__balanced_trees___elab()  ; nested package body
  store i1 true, ptr @ada__containers__bounded_hashed_maps.elab  ; Bounded_Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_sets.elab  ; Bounded_Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__vector_core.elab  ; Vector_Core body elaborated
  store i1 true, ptr @ada__containers__list_core.elab  ; List_Core body elaborated
  store i1 true, ptr @ada__containers__holder_core.elab  ; Holder_Core body elaborated
  store i1 true, ptr @ada__containers.elab  ; Containers body elaborated
  ret void
}


; String constants
@ada__containers.elab = linkonce_odr global i1 false
@ada__containers__exclusive_lock__release_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__generic_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_constrained_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_sort.elab = linkonce_odr global i1 false
@ada__containers__direct_storage.elab = linkonce_odr global i1 false
@ada__containers__indirect_storage.elab = linkonce_odr global i1 false
@ada__containers__vector_core.elab = linkonce_odr global i1 false
@ada__containers__list_core.elab = linkonce_odr global i1 false
@ada__containers__holder_core.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__initialize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__finalize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_cursors_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_elements_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__serials__next_s2701081346.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__fresh_serial_s2162345698.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__indefinite.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__trees.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__tables.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__sets.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__initialize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__finalize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__initialize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__finalize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__initialize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__finalize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees.elab = linkonce_odr global i1 false
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:43:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:45:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:47:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:50:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:52:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:54:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:56:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:58:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:61:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:63:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:65:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:67:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:69:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:72:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:74:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:76:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
declare void @sparrow__http__cors__preflight_routes__answer_s2990741513(ptr nonnull readonly nocapture dereferenceable(69), ptr nonnull readonly dereferenceable(1651), ptr nonnull noalias dereferenceable(51))  ; SEPARATE-boundary callee
declare void @sparrow__http__cors__shared_routes__answer_s3950349968(ptr nonnull readonly nocapture dereferenceable(85), ptr nonnull readonly dereferenceable(1651), ptr nonnull noalias dereferenceable(51))  ; SEPARATE-boundary callee
define linkonce_odr void @sparrow__http__cors__preflight_routes__run_s3868996537.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
  tail call void @sparrow__http__cors__preflight_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2)
  ret void
}
define linkonce_odr void @sparrow__http__cors__shared_routes__run_s3868996537.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
  tail call void @sparrow__http__cors__shared_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2)
  ret void
}
!7 = !{i8 0, i8 3}
