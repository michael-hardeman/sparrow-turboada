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
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr}, i8)
declare void @sparrow__base64__decode_s4034653504({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8, {ptr, ptr})
@sparrow__encoding__empty = external global ptr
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
declare void @sparrow__http__delivery__free_s3915727076(ptr nonnull dereferenceable(8))
declare i128 @sparrow__http__delivery__id_of_s3130228604(ptr nonnull readonly dereferenceable(1894))
declare void @sparrow__http__delivery__mailbox__push_s3915727076(ptr, ptr nonnull dereferenceable(8))
declare void @sparrow__http__delivery__mailbox__take_all_s3915727076(ptr, ptr nonnull dereferenceable(8))
declare {ptr, ptr} @sparrow__http__delivery__new_mailboxes_s2575955394(i32)
@sparrow__http__delivery__mailboxes = external global {ptr, ptr}
@sparrow__http__delivery__wakers = external global {ptr, ptr}
declare void @sparrow__http__delivery__post_s3915727076(ptr nonnull dereferenceable(8))
@sparrow__http__delivery__live = external global {ptr, ptr}
declare i8 @sparrow__http__delivery__is_live_s3565073231(ptr nonnull readonly dereferenceable(16))
@sparrow__http__delivery__endpoints = external global ptr
@sparrow__http__delivery__endpoint_total = external global i32
declare i32 @sparrow__http__delivery__register_s3408081469(ptr nonnull readonly dereferenceable(45))
@sparrow__http__delivery__client_closed = external global i16
declare void @sparrow__http__delivery__body_pipe__open_s3593564459(ptr, i32, i32)
declare void @sparrow__http__delivery__body_pipe__put_s3758170256(ptr, {ptr, ptr}, ptr nonnull dereferenceable(4))
declare void @sparrow__http__delivery__body_pipe__finish_s3825267641(ptr)
declare void @sparrow__http__delivery__body_pipe__break_s3150650146(ptr, i16)
declare ptr @sparrow__http__delivery__new_pipe_s2246348565()
@sparrow__http__delivery__lanes = external global {ptr, ptr}
declare i32 @sparrow__http__delivery__lane_of_s3523142677(ptr nonnull readonly dereferenceable(16))
@sparrow__http__delivery__pipes = external global {ptr, ptr}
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

  ; [sparrow-http-websockets.adb:13:4]
  ; CONST Handshake_Guid : {ptr, ptr}
@sparrow__http__websockets__handshake_guid.data = linkonce_odr constant [36 x i8] c"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
@sparrow__http__websockets__handshake_guid.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 36 }
@sparrow__http__websockets__handshake_guid = linkonce_odr constant {ptr, ptr} { ptr @sparrow__http__websockets__handshake_guid.data, ptr @sparrow__http__websockets__handshake_guid.bounds }

; ============================================================
; FUNCTION Accept_Key
  ; [sparrow-http-websockets.adb:15:4]
; ============================================================
define {ptr, ptr} @sparrow__http__websockets__accept_key_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %key_s12637 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %key_s12637
  ; [sparrow-http-websockets.adb:16:21]
  ; RETURN from Accept_Key
  ; apply Encode (function)
  ; apply Hash (function)
  %t6 = load {ptr, ptr}, ptr %key_s12637
  %t7 = load {ptr, ptr}, ptr @sparrow__http__websockets__handshake_guid
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds.14 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.15 = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first.16 = load i32, ptr %a1.first.addr.15
  %a1.last.addr.17 = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last.18 = load i32, ptr %a1.last.addr.17
  %a.data.19 = extractvalue {ptr, ptr} %t7, 0
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = sext i32 %a1.first.16 to i64
  %t27 = sext i32 %a1.last.18 to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = add i64 %t25, %t31
  %t33 = icmp eq i64 %t25, 0
  %t34 = select i1 %t33, i32 %a1.first.16, i32 %a1.first  ; result low (null-left → right's low)
  %t35 = sext i32 %t34 to i64
  %t36 = add i64 %t35, %t32
  %t37 = sub i64 %t36, 1  ; low + total_len - 1
  %t38 = sext i32 %a1.last.18 to i64
  %t39 = select i1 %t33, i64 %t38, i64 %t37  ; result high (null-left → right's high)
  %t40 = icmp ne i64 %t32, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L4:
  %a.block.bytes = add i64 %t32, 8  ; bounds and elements together
  %a.bounds.47 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.48 = getelementptr i8, ptr %a.bounds.47, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.48, ptr %a.data, i64 %t25, i1 false)
  %t49 = getelementptr i8, ptr %a.data.48, i64 %t25
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr %a.data.19, i64 %t31, i1 false)
  %t50 = trunc i64 %t39 to i32
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  store i32 %t34, ptr %a1.first.addr.51
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  store i32 %t50, ptr %a1.last.addr.52
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.48, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.47, 1
  %t55 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 5, {ptr, ptr} %fat)
  %t57 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %t55, i8 0)
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = sext i32 %a1.first.61 to i64
  %t65 = sext i32 %a1.last.63 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t70 = mul i64 %t69, 1
  %a.block.bytes.71 = add i64 %t70, 8  ; bounds and elements together
  %a.bounds.72 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.71)
  %a.data.73 = getelementptr i8, ptr %a.bounds.72, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.72, ptr %a.bounds.59, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.73, ptr %a.data.58, i64 %t70, i1 false)
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.72, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; FUNCTION Has_Token
  ; [sparrow-http-websockets.adb:19:4]
; ============================================================
define i8 @sparrow__http__websockets__has_token_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %value_s12639 = alloca {ptr, ptr}
  %token_s12640 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %start_s12641 = alloca i32
  %index_s12642 = alloca i32  ; loop parameter
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L7, label %L6, !prof !1  ; stack extent probe
L6:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L7
L7:
  store {ptr, ptr} %p0, ptr %value_s12639
  store {ptr, ptr} %p1, ptr %token_s12640
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-websockets.adb:20:7]
  ; VAR Start : i32
  %t8 = load {ptr, ptr}, ptr %value_s12639
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12641
  ; [sparrow-http-websockets.adb:22:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t13 = load {ptr, ptr}, ptr %value_s12639
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.15 = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first.16 = load i32, ptr %a1.first.addr.15
  %t18 = load {ptr, ptr}, ptr %value_s12639
  %a.bounds.19 = extractvalue {ptr, ptr} %t18, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = add i32 0, 1
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L9:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.16, %t25
  br i1 %Index.range.null, label %L14, label %L11, !prof !5  ; -> loop.exit / loop.init
L11:
  store i32 %a1.first.16, ptr %index_s12642
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L12
L12:
  %t30 = load i32, ptr %index_s12642
  %ss.mark.entry.32 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.32, ptr %ss.mark.31
  ; [sparrow-http-websockets.adb:23:10]
  ; IF statement
  ; -- evaluate condition
  %t33 = load i32, ptr %index_s12642
  %t35 = load {ptr, ptr}, ptr %value_s12639
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = icmp sgt i32 %t33, %a1.last.38
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Lorelse_check18
Lorelse_check18:
  br i1 %t41, label %Lorelse_done17, label %Lorelse_right16
Lorelse_right16:
  ; apply Value (symbol)
  %t42 = load {ptr, ptr}, ptr %value_s12639
  %a.data = extractvalue {ptr, ptr} %t42, 0
  %a.bounds.44 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = load i32, ptr %index_s12642
  %a.last = sext i32 %t49 to i64
  %t51 = sext i32 %a1.first.46 to i64
  %t52 = sext i32 %a1.last.48 to i64
  %index.offset = sub i64 %a.last, %t51  ; index - first
  %t54 = sub i64 %t52, %t51
  %t55 = add i64 %t54, 1
  %t56 = icmp slt i64 %t55, 1
  %index.room = select i1 %t56, i64 0, i64 %t55  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L19, label %L20, !prof !0
L19:
  br label %L10  ; index check failed
L20:
  %t59 = sext i32 %t49 to i64
  %t60 = sext i32 %a1.first.46 to i64
  %elt.offset = sub nsw i64 %t59, %t60  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t64 = add i8 0, 44
  %t65 = icmp eq i8 %a.elt, %t64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br label %Lorelse_merge21
Lorelse_merge21:
  br label %Lorelse_done17
Lorelse_done17:
  %t68 = phi i1 [ true, %Lorelse_check18 ], [ %t67, %Lorelse_merge21 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L22, label %L23  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L22:
  ; [sparrow-http-websockets.adb:24:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Equal_Ignoring_Case (function)
  ; apply Trim (function)
  ; apply Value (symbol)
  %t71 = load {ptr, ptr}, ptr %value_s12639
  %a.data.72 = extractvalue {ptr, ptr} %t71, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = load i32, ptr %start_s12641
  %t79 = load i32, ptr %index_s12642
  %t80 = add i32 0, 1
  %t82 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L25, label %L26, !prof !0
L25:
  br label %L10  ; arithmetic overflow
L26:
  %t85 = icmp slt i32 %t78, %a1.first.75
  %t86 = icmp sgt i32 %t78, %a1.last.77
  %t87 = or i1 %t85, %t86
  %t88 = icmp slt i32 %t83, %a1.first.75
  %t89 = or i1 %t87, %t88
  %t90 = icmp sgt i32 %t83, %a1.last.77
  %t91 = or i1 %t89, %t90
  %t92 = icmp sle i32 %t78, %t83
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L27, label %L28, !prof !0
L27:
  br label %L10  ; slice bound outside array
L28:
  %t94 = sub i32 %t78, %a1.first.75
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.72, i32 %t94  ; &A (slice'FIRST)
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t78, ptr %a1.first.addr.97
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t83, ptr %a1.last.addr.98
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t102 = call {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat, i8 2)
  %t103 = load {ptr, ptr}, ptr %token_s12640
  %t104 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t102, {ptr, ptr} %t103)
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L29, label %L30  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L29:
  ; [sparrow-http-websockets.adb:27:16]
  ; RETURN from Has_Token
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1
L30:
  br label %L24
  ; -- END IF
L24:
  ; [sparrow-http-websockets.adb:29:13]
  ; ASSIGN Start :=
  %t108 = load i32, ptr %index_s12642
  %t109 = add i32 0, 1
  %t111 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t108, i32 %t109)
  %t112 = extractvalue {i32, i1} %t111, 0
  %t113 = extractvalue {i32, i1} %t111, 1
  br i1 %t113, label %L31, label %L32, !prof !0
L31:
  br label %L10  ; arithmetic overflow
L32:
  %t117 = icmp sge i32 %t112, 1
  %t118 = icmp sle i32 %t112, 2147483647
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L34, label %L33, !prof !1
L33:
  br label %L10  ; bound check
L34:
  store i32 %t112, ptr %start_s12641  ; assignment
  br label %L15
L23:
  br label %L15
  ; -- END IF
L15:
  %ss.mark.held.120 = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.120)  ; secondary stack master left
  br label %L13
L13:
  %Index.at.last = icmp eq i32 %t30, %t25
  br i1 %Index.at.last, label %L14, label %L35  ; -> loop.exit / loop.inc
L35:
  %t122 = add nsw i32 %t30, 1
  store i32 %t122, ptr %index_s12642
  br label %L12
L14:
  ; [sparrow-http-websockets.adb:32:7]
  ; RETURN from Has_Token
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.124 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.124)  ; leaving every secondary stack master
  ret i8 0
}


; ============================================================
; FUNCTION Origin_Allowed
  ; [sparrow-http-websockets.adb:35:4]
; ============================================================
define i8 @sparrow__http__websockets__origin_allowed_s2526997186({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %origin_s12643 = alloca {ptr, ptr}
  %host_s12644 = alloca {ptr, ptr}
  %allowed_s12645 = alloca {ptr, ptr}
  %marker_s12646 = alloca i32
  %t61 = alloca i1  ; whether the elements agree
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %start_s12647 = alloca i32
  %index_s12648 = alloca i32  ; loop parameter
  %a.bounds.slot.226 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L37, label %L36, !prof !1  ; stack extent probe
L36:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L37
L37:
  store {ptr, ptr} %p0, ptr %origin_s12643
  store {ptr, ptr} %p1, ptr %host_s12644
  store {ptr, ptr} %p2, ptr %allowed_s12645
  ; [sparrow-http-websockets.adb:36:7]
  ; CONST Marker : i32
  ; apply Index (function)
  %t5 = load {ptr, ptr}, ptr %origin_s12643
  %t6 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t10 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t5, {ptr, ptr} %fat, i8 0)
  store i32 %t10, ptr %marker_s12646
  ; [sparrow-http-websockets.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %origin_s12643
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = add i32 0, 0
  %t26 = sext i32 %t24 to i64
  %t25 = icmp eq i64 %t23, %t26
  %t27 = zext i1 %t25 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_check41
Lorelse_check41:
  br i1 %t28, label %Lorelse_done40, label %Lorelse_right39
Lorelse_right39:
  %t29 = load {ptr, ptr}, ptr %allowed_s12645
  %t30 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd2, 1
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
  %a.bounds.44 = extractvalue {ptr, ptr} %fat.32, 1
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
  %a.data.57 = extractvalue {ptr, ptr} %fat.32, 0
  %t58 = icmp eq i64 %t43, 0
  %t59 = icmp eq i64 %t54, 0
  %t60 = and i1 %t58, %t59
  store i1 %t55, ptr %t61
  br i1 %t55, label %L42, label %L43
L42:
  %t62 = call i32 @memcmp (ptr %a.data, ptr %a.data.57, i64 %t43)
  %t63 = icmp eq i32 %t62, 0
  store i1 %t63, ptr %t61
  br label %L43
L43:
  %t64 = load i1, ptr %t61
  %t65 = or i1 %t60, %t64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br label %Lorelse_merge44
Lorelse_merge44:
  br label %Lorelse_done40
Lorelse_done40:
  %t68 = phi i1 [ true, %Lorelse_check41 ], [ %t67, %Lorelse_merge44 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L45, label %L46  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L45:
  ; [sparrow-http-websockets.adb:39:10]
  ; RETURN from Origin_Allowed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1

  ; -- ELSIF #1
  ; [sparrow-http-websockets.adb:40:7]
L46:
  %t73 = load {ptr, ptr}, ptr %allowed_s12645
  %a.bounds.74 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = sext i32 %a1.first.76 to i64
  %t80 = sext i32 %a1.last.78 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %t85 = add i32 0, 0
  %t87 = sext i32 %t85 to i64
  %t86 = icmp eq i64 %t84, %t87
  %t88 = zext i1 %t86 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L47, label %L48  ; ELSIF cond
L47:
  ; [sparrow-http-websockets.adb:41:10]
  ; RETURN from Origin_Allowed
  %t90 = load i32, ptr %marker_s12646
  %t91 = add i32 0, 0
  %t92 = icmp sgt i32 %t90, %t91
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br label %Landthen_check51
Landthen_check51:
  br i1 %t94, label %Landthen_right49, label %Landthen_done50
Landthen_right49:
  ; apply Equal_Ignoring_Case (function)
  ; apply Origin (symbol)
  %t95 = load {ptr, ptr}, ptr %origin_s12643
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = load i32, ptr %marker_s12646
  %t103 = add i32 0, 3
  %t105 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t102, i32 %t103)
  %t106 = extractvalue {i32, i1} %t105, 0
  %t107 = extractvalue {i32, i1} %t105, 1
  br i1 %t107, label %L52, label %L53, !prof !0
L52:
  br label %L54
L54:
  %t108 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t108)  ; arithmetic overflow
  unreachable
L53:
  %t110 = load {ptr, ptr}, ptr %origin_s12643
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = icmp slt i32 %t106, %a1.first.99
  %t115 = icmp sgt i32 %t106, %a1.last.101
  %t116 = or i1 %t114, %t115
  %t117 = icmp slt i32 %a1.last.113, %a1.first.99
  %t118 = or i1 %t116, %t117
  %t119 = icmp sgt i32 %a1.last.113, %a1.last.101
  %t120 = or i1 %t118, %t119
  %t121 = icmp sle i32 %t106, %a1.last.113
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L55, label %L56, !prof !0
L55:
  br label %L54  ; slice bound outside array
L56:
  %t123 = sub i32 %t106, %a1.first.99
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.96, i32 %t123  ; &A (slice'FIRST)
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t106, ptr %a1.first.addr.126
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.113, ptr %a1.last.addr.127
  %fat.data.128 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.129 = insertvalue {ptr, ptr} %fat.data.128, ptr %a.bounds.slot, 1
  %t130 = load {ptr, ptr}, ptr %host_s12644
  %t131 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.129, {ptr, ptr} %t130)
  %t132 = icmp ne i8 %t131, 0
  br label %Landthen_merge57
Landthen_merge57:
  br label %Landthen_done50
Landthen_done50:
  %t133 = phi i1 [ false, %Landthen_check51 ], [ %t132, %Landthen_merge57 ]
  %t134 = zext i1 %t133 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t134
L48:
  br label %L38
  ; -- END IF
L38:
  ; [sparrow-http-websockets.adb:44:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-websockets.adb:45:10]
  ; VAR Start : i32
  %t136 = load {ptr, ptr}, ptr %allowed_s12645
  %a.bounds.137 = extractvalue {ptr, ptr} %t136, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  store i32 %a1.first.139, ptr %start_s12647
  ; [sparrow-http-websockets.adb:47:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t141 = load {ptr, ptr}, ptr %allowed_s12645
  %a.bounds.142 = extractvalue {ptr, ptr} %t141, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %t146 = load {ptr, ptr}, ptr %allowed_s12645
  %a.bounds.147 = extractvalue {ptr, ptr} %t146, 1
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = add i32 0, 1
  %t152 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.149, i32 %t150)
  %t153 = extractvalue {i32, i1} %t152, 0
  %t154 = extractvalue {i32, i1} %t152, 1
  br i1 %t154, label %L58, label %L59, !prof !0
L58:
  br label %L54  ; arithmetic overflow
L59:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.144, %t153
  br i1 %Index.range.null, label %L63, label %L60, !prof !5  ; -> loop.exit / loop.init
L60:
  store i32 %a1.first.144, ptr %index_s12648
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L61
L61:
  %t157 = load i32, ptr %index_s12648
  ; [sparrow-http-websockets.adb:48:13]
  ; IF statement
  ; -- evaluate condition
  %t158 = load i32, ptr %index_s12648
  %t160 = load {ptr, ptr}, ptr %allowed_s12645
  %a.bounds.161 = extractvalue {ptr, ptr} %t160, 1
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t164 = icmp sgt i32 %t158, %a1.last.163
  %t165 = zext i1 %t164 to i8
  %t166 = icmp ne i8 %t165, 0
  br label %Lorelse_check67
Lorelse_check67:
  br i1 %t166, label %Lorelse_done66, label %Lorelse_right65
Lorelse_right65:
  ; apply Allowed (symbol)
  %t167 = load {ptr, ptr}, ptr %allowed_s12645
  %a.data.168 = extractvalue {ptr, ptr} %t167, 0
  %a.bounds.169 = extractvalue {ptr, ptr} %t167, 1
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.169, i32 0
  %a1.first.171 = load i32, ptr %a1.first.addr.170
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.169, i32 1
  %a1.last.173 = load i32, ptr %a1.last.addr.172
  %t174 = load i32, ptr %index_s12648
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first.171 to i64
  %t177 = sext i32 %a1.last.173 to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L68, label %L69, !prof !0
L68:
  br label %L54  ; index check failed
L69:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first.171 to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.168, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t189 = add i8 0, 32
  %t190 = icmp eq i8 %a.elt, %t189
  %t191 = zext i1 %t190 to i8
  %t192 = icmp ne i8 %t191, 0
  br label %Lorelse_merge70
Lorelse_merge70:
  br label %Lorelse_done66
Lorelse_done66:
  %t193 = phi i1 [ true, %Lorelse_check67 ], [ %t192, %Lorelse_merge70 ]
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L71, label %L72  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L71:
  ; [sparrow-http-websockets.adb:49:16]
  ; IF statement
  ; -- evaluate condition
  %t196 = load i32, ptr %index_s12648
  %t197 = load i32, ptr %start_s12647
  %t198 = icmp sgt i32 %t196, %t197
  %t199 = zext i1 %t198 to i8
  %t200 = icmp ne i8 %t199, 0
  br label %Landthen_check76
Landthen_check76:
  br i1 %t200, label %Landthen_right74, label %Landthen_done75
Landthen_right74:
  ; apply Equal_Ignoring_Case (function)
  ; apply Allowed (symbol)
  %t201 = load {ptr, ptr}, ptr %allowed_s12645
  %a.data.202 = extractvalue {ptr, ptr} %t201, 0
  %a.bounds.203 = extractvalue {ptr, ptr} %t201, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %t208 = load i32, ptr %start_s12647
  %t209 = load i32, ptr %index_s12648
  %t210 = add i32 0, 1
  %t212 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t209, i32 %t210)
  %t213 = extractvalue {i32, i1} %t212, 0
  %t214 = extractvalue {i32, i1} %t212, 1
  br i1 %t214, label %L77, label %L78, !prof !0
L77:
  br label %L54  ; arithmetic overflow
L78:
  %t215 = icmp slt i32 %t208, %a1.first.205
  %t216 = icmp sgt i32 %t208, %a1.last.207
  %t217 = or i1 %t215, %t216
  %t218 = icmp slt i32 %t213, %a1.first.205
  %t219 = or i1 %t217, %t218
  %t220 = icmp sgt i32 %t213, %a1.last.207
  %t221 = or i1 %t219, %t220
  %t222 = icmp sle i32 %t208, %t213
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L79, label %L80, !prof !0
L79:
  br label %L54  ; slice bound outside array
L80:
  %t224 = sub i32 %t208, %a1.first.205
  %slice.data.225 = getelementptr inbounds [1 x i8], ptr %a.data.202, i32 %t224  ; &A (slice'FIRST)
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 0
  store i32 %t208, ptr %a1.first.addr.227
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 1
  store i32 %t213, ptr %a1.last.addr.228
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %slice.data.225, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr %a.bounds.slot.226, 1
  %t231 = load {ptr, ptr}, ptr %origin_s12643
  %t232 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.230, {ptr, ptr} %t231)
  %t233 = icmp ne i8 %t232, 0
  br label %Landthen_merge81
Landthen_merge81:
  br label %Landthen_done75
Landthen_done75:
  %t234 = phi i1 [ false, %Landthen_check76 ], [ %t233, %Landthen_merge81 ]
  %t235 = zext i1 %t234 to i8
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L82, label %L83  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L82:
  ; [sparrow-http-websockets.adb:50:19]
  ; RETURN from Origin_Allowed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L83:
  br label %L73
  ; -- END IF
L73:
  ; [sparrow-http-websockets.adb:52:16]
  ; ASSIGN Start :=
  %t238 = load i32, ptr %index_s12648
  %t239 = add i32 0, 1
  %t241 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t238, i32 %t239)
  %t242 = extractvalue {i32, i1} %t241, 0
  %t243 = extractvalue {i32, i1} %t241, 1
  br i1 %t243, label %L84, label %L85, !prof !0
L84:
  br label %L54  ; arithmetic overflow
L85:
  %t247 = icmp sge i32 %t242, 1
  %t248 = icmp sle i32 %t242, 2147483647
  %t249 = and i1 %t247, %t248
  br i1 %t249, label %L87, label %L86, !prof !1
L86:
  br label %L54  ; bound check
L87:
  store i32 %t242, ptr %start_s12647  ; assignment
  br label %L64
L72:
  br label %L64
  ; -- END IF
L64:
  br label %L62
L62:
  %Index.at.last = icmp eq i32 %t157, %t153
  br i1 %Index.at.last, label %L63, label %L88  ; -> loop.exit / loop.inc
L88:
  %t251 = add nsw i32 %t157, 1
  store i32 %t251, ptr %index_s12648
  br label %L61
L63:
  ; [sparrow-http-websockets.adb:56:7]
  ; RETURN from Origin_Allowed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; PROCEDURE Forward_Message
  ; [sparrow-http-websockets.adb:63:4]
; ============================================================
define void @sparrow__http__websockets__forward_message_s3483960744(i64 %p0, ptr nonnull readonly dereferenceable(16) %p1, {ptr, ptr} %p2, i8 %p3, ptr nonnull readonly dereferenceable(159) %p4) {
entry:
  %state_s12655 = alloca i64
  %message_s12657 = alloca {ptr, ptr}
  %binary_s12658 = alloca i8
  %target__renamed_addr_s12660 = alloca ptr  ; renamed address slot
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L90, label %L89, !prof !1  ; stack extent probe
L89:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L90
L90:
  store i64 %p0, ptr %state_s12655
  %socket_s12656 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %message_s12657
  store i8 %p3, ptr %binary_s12658
  %context_s12659 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; apply To_Endpoint (function)
  %t5 = load i64, ptr %state_s12655
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L91, label %L92, !prof !0
L91:
  br label %L93
L93:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L92:
  store ptr %t7, ptr %target__renamed_addr_s12660
  ; [sparrow-http-websockets.adb:68:7]
  %t10 = load ptr, ptr %target__renamed_addr_s12660  ; renamed address
  %t11 = getelementptr i8, ptr %t10, i64 8  ; field
  %t12 = load {ptr, ptr}, ptr %t11  ; .On_Message
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L94, label %L95, !prof !0
L94:
  br label %L93  ; access check (null dereference)
L95:
  %t16 = load ptr, ptr %target__renamed_addr_s12660  ; renamed address
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  %t18 = load i64, ptr %t17  ; .State
  %t20 = load {ptr, ptr}, ptr %message_s12657
  %t21 = load i8, ptr %binary_s12658, !range !7
  call void %a.data(ptr %a.bounds, i64 %t18, ptr %socket_s12656, {ptr, ptr} %t20, i8 %t21, ptr %context_s12659)
  ret void
}


; ============================================================
; PROCEDURE Forward_Close
  ; [sparrow-http-websockets.adb:71:4]
; ============================================================
define void @sparrow__http__websockets__forward_close_s3892176962(i64 %p0, ptr nonnull readonly dereferenceable(16) %p1) {
entry:
  %state_s12663 = alloca i64
  %target__renamed_addr_s12665 = alloca ptr  ; renamed address slot
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L97, label %L96, !prof !1  ; stack extent probe
L96:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L97
L97:
  store i64 %p0, ptr %state_s12663
  %socket_s12664 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; apply To_Endpoint (function)
  %t5 = load i64, ptr %state_s12663
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L98, label %L99, !prof !0
L98:
  br label %L100
L100:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L99:
  store ptr %t7, ptr %target__renamed_addr_s12665
  ; [sparrow-http-websockets.adb:74:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load ptr, ptr %target__renamed_addr_s12665  ; renamed address
  %t11 = getelementptr i8, ptr %t10, i64 40  ; field
  %t12 = load {ptr, ptr}, ptr %t11  ; .On_Close
  %t13 = inttoptr i64 0 to ptr
  %t15 = extractvalue {ptr, ptr} %t12, 0
  %t14 = icmp ne ptr %t15, %t13
  %t16 = zext i1 %t14 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L102, label %L103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L102:
  ; [sparrow-http-websockets.adb:75:10]
  %t18 = load ptr, ptr %target__renamed_addr_s12665  ; renamed address
  %t19 = getelementptr i8, ptr %t18, i64 40  ; field
  %t20 = load {ptr, ptr}, ptr %t19  ; .On_Close
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L104, label %L105, !prof !0
L104:
  br label %L100  ; access check (null dereference)
L105:
  %t24 = load ptr, ptr %target__renamed_addr_s12665  ; renamed address
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = load i64, ptr %t25  ; .State
  call void %a.data(ptr %a.bounds, i64 %t26, ptr %socket_s12664)
  br label %L101
L103:
  br label %L101
  ; -- END IF
L101:
  ret void
}


; ============================================================
; FUNCTION Route
  ; [sparrow-http-routers.adb:24:7]
; ============================================================
define i320 @sparrow__http__websockets__upgrade_routes__route_s3467118591(ptr nonnull readonly nocapture dereferenceable(28) %p0) {
entry:
  %copy_s12679 = alloca ptr, align 8
  %t9 = alloca [40 x i8]  ; record aggregate
  %this_s12678 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:25:10]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__websockets__upgrade_routes__ptr_state, i64 28)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %this_s12678, i64 28, i1 false)
  store ptr %t6, ptr %copy_s12679
  ; [sparrow-http-routers.adb:27:10]
  ; RETURN from Route
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 16  ; field
  %t13 = getelementptr i8, ptr @sparrow__http__websockets__upgrade_routes__run_s3868996537.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t12
  %t16 = getelementptr i8, ptr %t9, i64 32  ; field
  %t18 = load ptr, ptr %copy_s12679
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L108, label %L109, !prof !0
L108:
  br label %L110
L110:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L109:
  %t17 = ptrtoint ptr %t18 to i64  ; 'ADDRESS (component)
  store i64 %t17, ptr %t16
  %t21 = load i320, ptr %t9, align 1  ; the result travels in registers
  ret i320 %t21
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-http-routers.adb:30:7]
; ============================================================
define void @sparrow__http__websockets__upgrade_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %context_s12680 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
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
  store i64 %p0, ptr %context_s12680
  %request_s12681 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12682 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:31:10]
  ; CALL Answer
  ; apply Answer (procedure)
  ; apply To_State (function)
  %t5 = load i64, ptr %context_s12680
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L113, label %L114, !prof !0
L113:
  br label %L115
L115:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L114:
  call void @sparrow__http__websockets__answer_s2694309336(ptr %t7, ptr %request_s12681, ptr %response_s12682)
  ret void
}


; Package body elaboration
define void @sparrow__http__websockets__upgrade_routes___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__websockets__upgrade_routes__route_s3467118591.elab  ; Route body elaborated
  store i1 true, ptr @sparrow__http__websockets__upgrade_routes__run_s3868996537.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__http__websockets__upgrade_routes.elab  ; Upgrade_Routes body elaborated
  ret void
}


; ============================================================
; FUNCTION Serve
  ; [sparrow-http-websockets.adb:82:4]
; ============================================================
define i320 @sparrow__http__websockets__serve_s3577581200(ptr %p0, i8 %p1, i32 %p2, {ptr, ptr} %p3) {
entry:
  %handlers_s12683 = alloca ptr
  %run_s12684 = alloca i8
  %max_message_s12685 = alloca i32
  %allowed_origins_s12686 = alloca {ptr, ptr}
  %number_s12687 = alloca i32
  %t5 = alloca [45 x i8]  ; record aggregate
  %t24 = alloca [28 x i8]  ; record aggregate
  %t62 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L119, label %L118, !prof !1  ; stack extent probe
L118:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L119
L119:
  store ptr %p0, ptr %handlers_s12683
  store i8 %p1, ptr %run_s12684
  store i32 %p2, ptr %max_message_s12685
  store {ptr, ptr} %p3, ptr %allowed_origins_s12686
  ; [sparrow-http-websockets.adb:88:7]
  ; CONST Number : i32
  ; apply Register (function)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = load ptr, ptr %handlers_s12683
  %t9 = icmp eq ptr %t8, null
  br i1 %t9, label %L120, label %L121, !prof !0
L120:
  br label %L122
L122:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L121:
  %t7 = ptrtoint ptr %t8 to i64  ; 'ADDRESS (component)
  store i64 %t7, ptr %t6
  %t11 = getelementptr i8, ptr %t5, i64 8  ; field
  %t12 = getelementptr i8, ptr @sparrow__http__websockets__forward_message_s3483960744.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t11
  %t15 = getelementptr i8, ptr %t5, i64 24  ; field
  %t16 = getelementptr i8, ptr @sparrow__http__websockets__forward_close_s3892176962.link, i64 0  ; 'Access
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr null, 1
  store {ptr, ptr} %fat.18, ptr %t15
  %t19 = getelementptr i8, ptr %t5, i64 40  ; field
  %t20 = load i8, ptr %run_s12684, !range !7
  store i8 %t20, ptr %t19
  %t21 = getelementptr i8, ptr %t5, i64 41  ; field
  %t22 = load i32, ptr %max_message_s12685
  store i32 %t22, ptr %t21
  %t23 = call i32 @sparrow__http__delivery__register_s3408081469(ptr %t5)
  store i32 %t23, ptr %number_s12687
  ; [sparrow-http-websockets.adb:95:7]
  ; RETURN from Serve
  ; apply Route (function)
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = load ptr, ptr %handlers_s12683
  store ptr %t26, ptr %t25
  %t27 = getelementptr i8, ptr %t24, i64 8  ; field
  %t28 = load i32, ptr %number_s12687
  store i32 %t28, ptr %t27
  %t29 = getelementptr i8, ptr %t24, i64 12  ; field
  %t30 = load {ptr, ptr}, ptr %allowed_origins_s12686
  %a.bounds = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t36 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t36, label %L123, label %L124
L124:
  %t39 = icmp sge i32 %a1.first, 1
  %t40 = icmp sle i32 %a1.first, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L126, label %L125, !prof !1
L125:
  br label %L122  ; bound check
L126:
  %t44 = icmp sge i32 %a1.last, 1
  %t45 = icmp sle i32 %a1.last, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L128, label %L127, !prof !1
L127:
  br label %L122  ; bound check
L128:
  br label %L123
L123:
  %t47 = sext i32 %a1.first to i64
  %t48 = sext i32 %a1.last to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %t54 = add i64 %t52, 8  ; the bounds lead the elements
  %t55 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t54)  ; collection pool
  %t56 = getelementptr i8, ptr %t55, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data, i64 %t52, i1 false)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %t55, i32 0
  store i32 %a1.first, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %t55, i32 1
  store i32 %a1.last, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %t55, 1
  store {ptr, ptr} %fat.60, ptr %t29
  %t61 = call i320 @sparrow__http__websockets__upgrade_routes__route_s3467118591(ptr %t24)
  store i320 %t61, ptr %t62, align 8
  %t63 = load i320, ptr %t62, align 1  ; the result travels in registers
  ret i320 %t63
}


; ============================================================
; PROCEDURE Answer
  ; [sparrow-http-websockets.adb:99:4]
; ============================================================
define void @sparrow__http__websockets__answer_s2694309336(ptr nonnull readonly dereferenceable(28) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %key_s12691 = alloca {ptr, ptr}
  %t105 = alloca i1  ; whether the elements agree
  %t208 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L130, label %L129, !prof !1  ; stack extent probe
L129:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L130
L130:
  %this_s12688 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12689 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12690 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-websockets.adb:100:7]
  ; CONST Key : {ptr, ptr}
  ; apply Header (function)
  %t8 = getelementptr [17 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %t11 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat)
  store {ptr, ptr} %t11, ptr %key_s12691  ; the object IS the result
  ; [sparrow-http-websockets.adb:102:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Token (function)
  ; apply Header (function)
  %t13 = getelementptr [7 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd4, 1
  %t16 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat.15)
  %t17 = getelementptr [9 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd5, 1
  %t20 = call i8 @sparrow__http__websockets__has_token_s3429916118({ptr, ptr} %t16, {ptr, ptr} %fat.19)
  %t22 = icmp ne i8 %t20, 0
  %t23 = xor i1 %t22, 1
  %t21 = zext i1 %t23 to i8
  %t24 = icmp ne i8 %t21, 0
  br label %Lorelse_check134
Lorelse_check134:
  br i1 %t24, label %Lorelse_done133, label %Lorelse_right132
Lorelse_right132:
  ; apply Has_Token (function)
  ; apply Header (function)
  %t26 = getelementptr [10 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd6, 1
  %t29 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat.28)
  %t30 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd7, 1
  %t33 = call i8 @sparrow__http__websockets__has_token_s3429916118({ptr, ptr} %t29, {ptr, ptr} %fat.32)
  %t35 = icmp ne i8 %t33, 0
  %t36 = xor i1 %t35, 1
  %t34 = zext i1 %t36 to i8
  %t37 = icmp ne i8 %t34, 0
  br label %Lorelse_merge135
Lorelse_merge135:
  br label %Lorelse_done133
Lorelse_done133:
  %t38 = phi i1 [ true, %Lorelse_check134 ], [ %t37, %Lorelse_merge135 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_check138
Lorelse_check138:
  br i1 %t40, label %Lorelse_done137, label %Lorelse_right136
Lorelse_right136:
  %t42 = load {ptr, ptr}, ptr %key_s12691
  %a.bounds = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t48 = sext i32 %a1.first to i64
  %t49 = sext i32 %a1.last to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = add i32 0, 24
  %t56 = sext i32 %t54 to i64
  %t55 = icmp ne i64 %t53, %t56
  %t57 = zext i1 %t55 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Lorelse_merge139
Lorelse_merge139:
  br label %Lorelse_done137
Lorelse_done137:
  %t59 = phi i1 [ true, %Lorelse_check138 ], [ %t58, %Lorelse_merge139 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L140, label %L141  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L140:
  ; [sparrow-http-websockets.adb:106:10]
  ; CALL Send
  ; apply Send (procedure)
  %t64 = getelementptr [35 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd8, 1
  %t67 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  call void @sparrow__http__responses__send_s3223637838(ptr %response_s12690, i16 400, {ptr, ptr} %fat.66, {ptr, ptr} %t67)
  ; [sparrow-http-websockets.adb:107:10]
  ; RETURN from Answer
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-http-websockets.adb:108:7]
L141:
  ; apply Header (function)
  %t70 = getelementptr [21 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd9, 1
  %t73 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat.72)
  %t74 = getelementptr [2 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd10, 1
  %a.bounds.77 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = sext i32 %a1.first.79 to i64
  %t83 = sext i32 %a1.last.81 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %a.bounds.88 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = icmp eq i64 %t87, %t98
  %a.data = extractvalue {ptr, ptr} %t73, 0
  %a.data.101 = extractvalue {ptr, ptr} %fat.76, 0
  %t102 = icmp eq i64 %t87, 0
  %t103 = icmp eq i64 %t98, 0
  %t104 = and i1 %t102, %t103
  store i1 %t99, ptr %t105
  br i1 %t99, label %L142, label %L143
L142:
  %t106 = call i32 @memcmp (ptr %a.data, ptr %a.data.101, i64 %t87)
  %t107 = icmp eq i32 %t106, 0
  store i1 %t107, ptr %t105
  br label %L143
L143:
  %t108 = load i1, ptr %t105
  %t109 = or i1 %t104, %t108
  %t110 = xor i1 %t109, 1
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L144, label %L145  ; ELSIF cond
L144:
  ; [sparrow-http-websockets.adb:109:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t114 = getelementptr [21 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd11, 1
  %t117 = getelementptr [2 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd12, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12690, {ptr, ptr} %fat.116, {ptr, ptr} %fat.119)
  ; [sparrow-http-websockets.adb:110:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__responses__fail_s3285478788(ptr %response_s12690, i16 426)
  ; [sparrow-http-websockets.adb:111:10]
  ; RETURN from Answer
  %ss.mark.held.122 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.122)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #2
  ; [sparrow-http-websockets.adb:112:7]
L145:
  ; apply Origin_Allowed (function)
  ; apply Header (function)
  %t124 = getelementptr [6 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %t124, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr @.bnd13, 1
  %t127 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat.126)
  ; apply Header (function)
  %t129 = getelementptr [4 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd14, 1
  %t132 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12689, {ptr, ptr} %fat.131)
  %t134 = getelementptr i8, ptr %this_s12688, i64 12  ; field
  %t135 = load {ptr, ptr}, ptr %t134  ; .Allowed_Origins
  %a.data.137 = extractvalue {ptr, ptr} %t135, 0
  %t138 = icmp eq ptr %a.data.137, null
  br i1 %t138, label %L146, label %L147, !prof !0
L146:
  br label %L148
L148:
  %t139 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t139)  ; access check (null dereference)
  unreachable
L147:
  %t140 = call i8 @sparrow__http__websockets__origin_allowed_s2526997186({ptr, ptr} %t127, {ptr, ptr} %t132, {ptr, ptr} %t135)
  %t142 = icmp ne i8 %t140, 0
  %t143 = xor i1 %t142, 1
  %t141 = zext i1 %t143 to i8
  %t144 = icmp ne i8 %t141, 0
  br i1 %t144, label %L149, label %L150  ; ELSIF cond
L149:
  ; [sparrow-http-websockets.adb:115:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__responses__fail_s3285478788(ptr %response_s12690, i16 403)
  ; [sparrow-http-websockets.adb:116:10]
  ; RETURN from Answer
  %ss.mark.held.147 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.147)  ; leaving every secondary stack master
  ret void
L150:
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-http-websockets.adb:119:7]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__http__responses__clear_s4078500789(ptr %response_s12690)
  ; [sparrow-http-websockets.adb:120:7]
  ; ASSIGN .Status :=
  %t150 = getelementptr i8, ptr %response_s12690, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 101, ptr %t150  ; assignment
  ; [sparrow-http-websockets.adb:121:7]
  ; ASSIGN .Mode :=
  %t153 = getelementptr i8, ptr %response_s12690, i64 45  ; field
  ; bound check omitted: the operands confine the value to Response_Mode
  store i8 2, ptr %t153  ; assignment
  ; [sparrow-http-websockets.adb:122:7]
  ; ASSIGN .Endpoint :=
  %t156 = getelementptr i8, ptr %response_s12690, i64 47  ; field
  %t158 = getelementptr i8, ptr %this_s12688, i64 8  ; field
  %t159 = load i32, ptr %t158  ; .Number
  store i32 %t159, ptr %t156  ; assignment
  ; [sparrow-http-websockets.adb:123:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t161 = getelementptr [7 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.162 = insertvalue {ptr, ptr} undef, ptr %t161, 0
  %fat.163 = insertvalue {ptr, ptr} %fat.data.162, ptr @.bnd15, 1
  %t164 = getelementptr [9 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr @.bnd16, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12690, {ptr, ptr} %fat.163, {ptr, ptr} %fat.166)
  ; [sparrow-http-websockets.adb:124:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t168 = getelementptr [10 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd17, 1
  %t171 = getelementptr [7 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd18, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12690, {ptr, ptr} %fat.170, {ptr, ptr} %fat.173)
  ; [sparrow-http-websockets.adb:125:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t175 = getelementptr [20 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd19, 1
  ; apply Accept_Key (function)
  %t178 = load {ptr, ptr}, ptr %key_s12691
  %t179 = call {ptr, ptr} @sparrow__http__websockets__accept_key_s2511072277({ptr, ptr} %t178)
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12690, {ptr, ptr} %fat.177, {ptr, ptr} %t179)
  ; [sparrow-http-websockets.adb:126:7]
  ; IF statement
  ; -- evaluate condition
  %t181 = getelementptr i8, ptr %this_s12688, i64 0  ; field
  %t182 = load ptr, ptr %t181  ; .Handlers
  %t183 = icmp eq ptr %t182, null
  br i1 %t183, label %L152, label %L153, !prof !0
L152:
  br label %L148  ; access check (null dereference)
L153:
  %t184 = getelementptr i8, ptr %t182, i64 24  ; field
  %t185 = load {ptr, ptr}, ptr %t184  ; .On_Open
  %t186 = inttoptr i64 0 to ptr
  %t188 = extractvalue {ptr, ptr} %t185, 0
  %t187 = icmp ne ptr %t188, %t186
  %t189 = zext i1 %t187 to i8
  %t190 = icmp ne i8 %t189, 0
  br i1 %t190, label %L154, label %L155  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L154:
  ; [sparrow-http-websockets.adb:127:10]
  %t192 = getelementptr i8, ptr %this_s12688, i64 0  ; field
  %t193 = load ptr, ptr %t192  ; .Handlers
  %t194 = icmp eq ptr %t193, null
  br i1 %t194, label %L156, label %L157, !prof !0
L156:
  br label %L148  ; access check (null dereference)
L157:
  %t195 = getelementptr i8, ptr %t193, i64 24  ; field
  %t196 = load {ptr, ptr}, ptr %t195  ; .On_Open
  %a.data.197 = extractvalue {ptr, ptr} %t196, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %t196, 1
  %t199 = icmp eq ptr %a.data.197, null
  br i1 %t199, label %L158, label %L159, !prof !0
L158:
  br label %L148  ; access check (null dereference)
L159:
  %t201 = getelementptr i8, ptr %this_s12688, i64 0  ; field
  %t202 = load ptr, ptr %t201  ; .Handlers
  %t203 = icmp eq ptr %t202, null
  br i1 %t203, label %L160, label %L161, !prof !0
L160:
  br label %L148  ; access check (null dereference)
L161:
  %t204 = getelementptr i8, ptr %t202, i64 0  ; field
  %t205 = load i64, ptr %t204  ; .State
  ; apply Connection (function)
  %t207 = call i128 @sparrow__http__requests__connection_s3804695972(ptr %request_s12689)
  store i128 %t207, ptr %t208, align 8
  call void %a.data.197(ptr %a.bounds.198, i64 %t205, ptr %t208, ptr %request_s12689)
  br label %L151
L155:
  br label %L151
  ; -- END IF
L151:
  %ss.mark.held.210 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.210)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__http__websockets___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L163, label %L162, !prof !1  ; stack extent probe
L162:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L163
L163:
  store i1 true, ptr @sparrow__http__websockets__accept_key_s2511072277.elab  ; Accept_Key body elaborated
  store i1 true, ptr @sparrow__http__websockets__origin_allowed_s2526997186.elab  ; Origin_Allowed body elaborated
  call void @sparrow__http__websockets__upgrade_routes___elab()  ; nested package body
  store i1 true, ptr @sparrow__http__websockets__serve_s3577581200.elab  ; Serve body elaborated
  store i1 true, ptr @sparrow__http__websockets__answer_s2694309336.elab  ; Answer body elaborated
  store i1 true, ptr @sparrow__http__websockets.elab  ; Websockets body elaborated
  ret void
}


; String constants
@sparrow__http__websockets.elab = linkonce_odr global i1 false
@sparrow__http__websockets__serve_s3577581200.elab = linkonce_odr global i1 false
@sparrow__http__websockets__accept_key_s2511072277.elab = linkonce_odr global i1 false
@sparrow__http__websockets__origin_allowed_s2526997186.elab = linkonce_odr global i1 false
@sparrow__http__websockets__has_token_s3429916118.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"://", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__http__websockets__forward_message_s3483960744.elab = linkonce_odr global i1 false
@sparrow__http__websockets__forward_close_s3892176962.elab = linkonce_odr global i1 false
@sparrow__http__websockets__answer_s2694309336.elab = linkonce_odr global i1 false
@sparrow__http__websockets__upgrade_routes__route_s3467118591.elab = linkonce_odr global i1 false
@sparrow__http__websockets__upgrade_routes__run_s3868996537.elab = linkonce_odr global i1 false
@sparrow__http__websockets__upgrade_routes.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__websockets__upgrade_routes__ptr_state = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__websockets__upgrade_routes__ptr_state
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@.str3 = private unnamed_addr constant [17 x i8] c"Sec-WebSocket-Key", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [7 x i8] c"Upgrade", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [9 x i8] c"websocket", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [10 x i8] c"Connection", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [7 x i8] c"upgrade", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [35 x i8] c"A WebSocket handshake was expected.", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [21 x i8] c"Sec-WebSocket-Version", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [2 x i8] c"13", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [21 x i8] c"Sec-WebSocket-Version", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [2 x i8] c"13", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [6 x i8] c"Origin", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [4 x i8] c"Host", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [7 x i8] c"Upgrade", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [9 x i8] c"websocket", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [10 x i8] c"Connection", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [7 x i8] c"Upgrade", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [20 x i8] c"Sec-WebSocket-Accept", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims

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


; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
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
  br i1 %stack.fits, label %L563, label %L562, !prof !1  ; stack extent probe
L562:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L563
L563:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L565, label %L564, !prof !1
L564:
  br label %L566
L566:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L565:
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
declare void @sparrow__http__websockets__upgrade_routes__answer_s2694309336(ptr nonnull readonly dereferenceable(28), ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))  ; SEPARATE-boundary callee
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
define linkonce_odr void @sparrow__http__websockets__upgrade_routes__run_s3868996537.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
  tail call void @sparrow__http__websockets__upgrade_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2)
  ret void
}
define linkonce_odr void @sparrow__http__websockets__forward_message_s3483960744.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(16) %p1, {ptr, ptr} %p2, i8 %p3, ptr nonnull readonly dereferenceable(159) %p4) {
  tail call void @sparrow__http__websockets__forward_message_s3483960744(i64 %p0, ptr nonnull readonly dereferenceable(16) %p1, {ptr, ptr} %p2, i8 %p3, ptr nonnull readonly dereferenceable(159) %p4)
  ret void
}
define linkonce_odr void @sparrow__http__websockets__forward_close_s3892176962.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(16) %p1) {
  tail call void @sparrow__http__websockets__forward_close_s3892176962(i64 %p0, ptr nonnull readonly dereferenceable(16) %p1)
  ret void
}
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 3}
