; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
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
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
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

define linkonce_odr void @__ada_pool_free(ptr %pool, ptr %block, i64 %size) uwtable {
entry:
  %absent = icmp eq ptr %block, null
  br i1 %absent, label %done, label %sized
sized:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %guard, label %large
guard:
  %mark = getelementptr inbounds i8, ptr %block, i64 8
  %stale = load i64, ptr %mark
  %twice = icmp eq i64 %stale, -5933422213868888189
  br i1 %twice, label %erroneous, label %push
push:
  %none.put = icmp eq i64 %size, 0
  %least.put = select i1 %none.put, i64 1, i64 %size
  %under.put = sub i64 %least.put, 1
  %class.put = lshr i64 %under.put, 4
  %list.put = getelementptr inbounds ptr, ptr %pool, i64 %class.put  ; the free list of the class
  %steps.put = add i64 %class.put, 1
  %block.put = shl i64 %steps.put, 4  ; the class block
  %lock.put = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.put = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.put = icmp ne i8 %shared.put, 0
  br i1 %guarded.put, label %spin.put, label %held.put
spin.put:
  %was.put = atomicrmw xchg ptr %lock.put, i32 1 acquire, align 4
  %busy.put = icmp ne i32 %was.put, 0
  br i1 %busy.put, label %spin.put, label %held.put
held.put:
  %head = load ptr, ptr %list.put
  store ptr %head, ptr %block
  store i64 -5933422213868888189, ptr %mark  ; freed
  store ptr %block, ptr %list.put
  br i1 %guarded.put, label %unlock.put, label %pushed
unlock.put:
  store atomic i32 0, ptr %lock.put release, align 4
  br label %pushed
pushed:
  ret void
large:
  call void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size)
  br label %done
done:
  ret void
erroneous:
  %e = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size) nounwind noinline {
entry:
  %node = getelementptr inbounds i8, ptr %block, i64 -16
  %whole = add i64 %size, 16
  %lock.cut = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.cut = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.cut = icmp ne i8 %shared.cut, 0
  br i1 %guarded.cut, label %spin.cut, label %held.cut
spin.cut:
  %was.cut = atomicrmw xchg ptr %lock.cut, i32 1 acquire, align 4
  %busy.cut = icmp ne i32 %was.cut, 0
  br i1 %busy.cut, label %spin.cut, label %held.cut
held.cut:
  %next = load ptr, ptr %node
  %back = getelementptr inbounds i8, ptr %node, i64 8
  %prev = load ptr, ptr %back
  %leading = icmp eq ptr %prev, null
  br i1 %leading, label %behead, label %bridge
behead:
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  store ptr %next, ptr %large
  br label %rejoin
bridge:
  store ptr %next, ptr %prev
  br label %rejoin
rejoin:
  %trailing = icmp ne ptr %next, null
  br i1 %trailing, label %relink, label %credit
relink:
  %ahead = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %prev, ptr %ahead
  br label %credit
credit:
  %refund = sub i64 0, %whole
  call void @__ada_collection_adjust(ptr %pool, i64 %refund)
  br i1 %guarded.cut, label %unlock.cut, label %cut.done
unlock.cut:
  store atomic i32 0, ptr %lock.cut release, align 4
  br label %cut.done
cut.done:
  call void @free (ptr %node)
  ret void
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
; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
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

define linkonce_odr void @__ada_pend_text(ptr %text, i64 %length) nounwind {
entry:
  %empty = icmp slt i64 %length, 1
  br i1 %empty, label %none, label %some
none:
  store ptr null, ptr @__pending_detail
  ret void
some:
  %long = icmp sgt i64 %length, 200
  %kept = select i1 %long, i64 200, i64 %length
  call void @llvm.memmove.p0.p0.i64(ptr @__exception_message, ptr %text, i64 %kept, i1 false)
  %end = getelementptr i8, ptr @__exception_message, i64 %kept
  store i8 0, ptr %end
  store ptr @__exception_message, ptr @__pending_detail
  ret void
}

define linkonce_odr void @__ada_pend_message({ptr, ptr} %message) nounwind {
entry:
  %data = extractvalue {ptr, ptr} %message, 0
  %message_bptr = extractvalue {ptr, ptr} %message, 1
  %low_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 0
  %low = load i32, ptr %low_gep
  %high_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 1
  %high = load i32, ptr %high_gep
  %low64 = sext i32 %low to i64
  %high64 = sext i32 %high to i64
  %span = sub i64 %high64, %low64
  %length = add i64 %span, 1
  call void @__ada_pend_text(ptr %data, i64 %length)
  ret void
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

; ---- Integer'IMAGE and Modular'IMAGE: a sign or a leading blank, then the digits ----
define linkonce_odr {ptr, ptr} @__ada_integer_image(i64 %val) uwtable {
entry:
  %buf = call ptr @__ada_sec_stack_alloc(i64 24)
  %neg = icmp slt i64 %val, 0
  %negated = sub i64 0, %val
  %mag = select i1 %neg, i64 %negated, i64 %val  ; magnitude, read unsigned
  br label %digit
digit:
  %rest = phi i64 [ %mag, %entry ], [ %quotient, %digit ]
  %above = phi i64 [ 24, %entry ], [ %at, %digit ]
  %at = sub i64 %above, 1
  %digit_value = urem i64 %rest, 10
  %quotient = udiv i64 %rest, 10
  %digit_byte = trunc i64 %digit_value to i8
  %digit_char = add i8 %digit_byte, 48  ; '0'
  %digit_slot = getelementptr inbounds i8, ptr %buf, i64 %at
  store i8 %digit_char, ptr %digit_slot
  %last_digit = icmp eq i64 %quotient, 0
  br i1 %last_digit, label %sign, label %digit
sign:
  %start_at = sub i64 %at, 1
  %sign_char = select i1 %neg, i8 45, i8 32  ; '-' or ' '
  %start = getelementptr inbounds i8, ptr %buf, i64 %start_at
  store i8 %sign_char, ptr %start
  %len64 = sub i64 24, %start_at
  %len_bt = trunc i64 %len64 to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %start, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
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
@sparrow__http__route_patterns__max_index = external global i32
declare i8 @sparrow__http__route_patterns__check_s3638679388({ptr, ptr})
declare i8 @sparrow__http__route_patterns__matches_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__route_patterns__find_captures_s3453090291({ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(128), ptr nonnull dereferenceable(4))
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
; PROCEDURE Handle
  ; [sparrow-http-routers.adb:12:4]
; ============================================================
define void @sparrow__http__routers__handle_s4241686456(ptr nonnull readonly dereferenceable(40) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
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
  %this_s12361 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12362 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12363 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:13:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12361, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Action
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp ne ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-routers.adb:14:10]
  %t14 = getelementptr i8, ptr %this_s12361, i64 0  ; field
  %t15 = load {ptr, ptr}, ptr %t14  ; .Action
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L7:
  call void %a.data(ptr %a.bounds, ptr %request_s12362, ptr %response_s12363)
  br label %L3
L5:
  ; -- ELSE branch
  ; [sparrow-http-routers.adb:16:10]
  %t23 = getelementptr i8, ptr %this_s12361, i64 16  ; field
  %t24 = load {ptr, ptr}, ptr %t23  ; .Run
  %a.data.25 = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %t24, 1
  %t27 = icmp eq ptr %a.data.25, null
  br i1 %t27, label %L9, label %L10, !prof !0
L9:
  br label %L8  ; access check (null dereference)
L10:
  %t29 = getelementptr i8, ptr %this_s12361, i64 32  ; field
  %t30 = load i64, ptr %t29  ; .Context
  call void %a.data.25(ptr %a.bounds.26, i64 %t30, ptr %request_s12362, ptr %response_s12363)
  br label %L3
  ; -- END IF
L3:
  ret void
}


; ============================================================
; FUNCTION Keep
  ; [sparrow-http-routers.adb:35:4]
; ============================================================
define ptr @sparrow__http__routers__keep_s3752267852(ptr nonnull readonly nocapture dereferenceable(40) %p0) {
entry:
  %copy_s12376 = alloca ptr, align 8
  %action_s12375 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:36:7]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__routers__owned_route, i64 40)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %action_s12375, i64 40, i1 false)
  store ptr %t6, ptr %copy_s12376
  ; [sparrow-http-routers.adb:38:7]
  ; RETURN from Keep
  ; apply Route_Handler_Access (type conversion)
  %t9 = load ptr, ptr %copy_s12376
  ret ptr %t9
}


; ============================================================
; PROCEDURE Check_Pattern
  ; [sparrow-http-routers.adb:45:4]
; ============================================================
define void @sparrow__http__routers__check_pattern_s2428157781({ptr, ptr} %p0) {
entry:
  %pattern_s12378 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %found_s12393 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L14, label %L13, !prof !1  ; stack extent probe
L13:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L14
L14:
  store {ptr, ptr} %p0, ptr %pattern_s12378
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-routers.adb:47:7]
  ; CONST Found : i8
  ; [sparrow-http-routers.adb:47:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sgt i32 %a1.last, 2147483645
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L16, label %L17  ; IF expression condition
L16:
  br label %L18
L18:
  br label %L15
L17:
  ; apply Check (function)
  %t17 = load {ptr, ptr}, ptr %pattern_s12378
  %t18 = call i8 @sparrow__http__route_patterns__check_s3638679388({ptr, ptr} %t17)
  br label %L19
L19:
  br label %L15
L15:
  %t19 = phi i8 [ 1, %L18 ], [ %t18, %L19 ]
  store i8 %t19, ptr %found_s12393
  ; [sparrow-http-routers.adb:49:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t20 = load i8, ptr %found_s12393, !range !7
  ; -- dispatch 6 alternative(s): 6 switch entry(s), 0 range compare(s)
  switch i8 %t20, label %L20 [ i8 0, label %L21 i8 1, label %L22 i8 2, label %L23 i8 3, label %L24 i8 4, label %L25 i8 5, label %L26 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L21)
L21:
  br label %L20
  ; -- alternative #2 body (L22)
L22:
  ; [sparrow-http-routers.adb:53:13]
  ; RAISE sparrow__http__routers__invalid_pattern
  ; apply To_String (function)
  %t21 = getelementptr [33 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t24 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds.25 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %t24, 0
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last.29 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = sext i32 %a1.first.33 to i64
  %t44 = sext i32 %a1.last.35 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t42, 0
  %t51 = select i1 %t50, i32 %a1.first.33, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = sext i32 %t51 to i64
  %t53 = add i64 %t52, %t49
  %t54 = sub i64 %t53, 1  ; low + total_len - 1
  %t55 = sext i32 %a1.last.35 to i64
  %t56 = select i1 %t50, i64 %t55, i64 %t54  ; result high (null-left → right's high)
  %t57 = icmp ne i64 %t49, 0
  %t59 = sext i32 2147483647 to i64
  %t60 = icmp sgt i64 %t56, %t59
  %t61 = and i1 %t60, %t57  ; upper-bound check (non-null result)
  br i1 %t61, label %L27, label %L28, !prof !0
L27:
  br label %L29
L29:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; catenation result upper bound exceeds index subtype
  unreachable
L28:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.64 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.65 = getelementptr i8, ptr %a.bounds.64, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.65, ptr %a.data, i64 %t42, i1 false)
  %t66 = getelementptr i8, ptr %a.data.65, i64 %t42
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr %a.data.36, i64 %t48, i1 false)
  %t67 = trunc i64 %t56 to i32
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  store i32 %t51, ptr %a1.first.addr.68
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  store i32 %t67, ptr %a1.last.addr.69
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %a.data.65, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr %a.bounds.64, 1
  %t72 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.71)
  call void @__ada_pend_message({ptr, ptr} %t72)
  %t73 = ptrtoint ptr @__exc.sparrow__http__routers__invalid_pattern to i64
  call void @__ada_raise(i64 %t73)  ; raise statement
  unreachable
  ; -- alternative #3 body (L23)
L23:
  ; [sparrow-http-routers.adb:55:13]
  ; RAISE sparrow__http__routers__invalid_pattern
  ; apply To_String (function)
  %t74 = getelementptr [46 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd2, 1
  %t77 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %fat.76, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %a.data.89 = extractvalue {ptr, ptr} %t77, 0
  %t90 = sext i32 %a1.first.80 to i64
  %t91 = sext i32 %a1.last.82 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = sext i32 %a1.first.86 to i64
  %t97 = sext i32 %a1.last.88 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %t102 = add i64 %t95, %t101
  %t103 = icmp eq i64 %t95, 0
  %t104 = select i1 %t103, i32 %a1.first.86, i32 %a1.first.80  ; result low (null-left → right's low)
  %t105 = sext i32 %t104 to i64
  %t106 = add i64 %t105, %t102
  %t107 = sub i64 %t106, 1  ; low + total_len - 1
  %t108 = sext i32 %a1.last.88 to i64
  %t109 = select i1 %t103, i64 %t108, i64 %t107  ; result high (null-left → right's high)
  %t110 = icmp ne i64 %t102, 0
  %t112 = sext i32 2147483647 to i64
  %t113 = icmp sgt i64 %t109, %t112
  %t114 = and i1 %t113, %t110  ; upper-bound check (non-null result)
  br i1 %t114, label %L30, label %L31, !prof !0
L30:
  br label %L29  ; catenation result upper bound exceeds index subtype
L31:
  %a.block.bytes.115 = add i64 %t102, 8  ; bounds and elements together
  %a.bounds.116 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.115)
  %a.data.117 = getelementptr i8, ptr %a.bounds.116, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.117, ptr %a.data.83, i64 %t95, i1 false)
  %t118 = getelementptr i8, ptr %a.data.117, i64 %t95
  call void @llvm.memcpy.p0.p0.i64(ptr %t118, ptr %a.data.89, i64 %t101, i1 false)
  %t119 = trunc i64 %t109 to i32
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  store i32 %t104, ptr %a1.first.addr.120
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  store i32 %t119, ptr %a1.last.addr.121
  %fat.data.122 = insertvalue {ptr, ptr} undef, ptr %a.data.117, 0
  %fat.123 = insertvalue {ptr, ptr} %fat.data.122, ptr %a.bounds.116, 1
  %t124 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.123)
  call void @__ada_pend_message({ptr, ptr} %t124)
  %t125 = ptrtoint ptr @__exc.sparrow__http__routers__invalid_pattern to i64
  call void @__ada_raise(i64 %t125)  ; raise statement
  unreachable
  ; -- alternative #4 body (L24)
L24:
  ; [sparrow-http-routers.adb:57:13]
  ; RAISE sparrow__http__routers__invalid_pattern
  ; apply To_String (function)
  %t126 = getelementptr [40 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd3, 1
  %t129 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds.130 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %a.data.135 = extractvalue {ptr, ptr} %fat.128, 0
  %a.bounds.136 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %a.data.141 = extractvalue {ptr, ptr} %t129, 0
  %t142 = sext i32 %a1.first.132 to i64
  %t143 = sext i32 %a1.last.134 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %t148 = sext i32 %a1.first.138 to i64
  %t149 = sext i32 %a1.last.140 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t154 = add i64 %t147, %t153
  %t155 = icmp eq i64 %t147, 0
  %t156 = select i1 %t155, i32 %a1.first.138, i32 %a1.first.132  ; result low (null-left → right's low)
  %t157 = sext i32 %t156 to i64
  %t158 = add i64 %t157, %t154
  %t159 = sub i64 %t158, 1  ; low + total_len - 1
  %t160 = sext i32 %a1.last.140 to i64
  %t161 = select i1 %t155, i64 %t160, i64 %t159  ; result high (null-left → right's high)
  %t162 = icmp ne i64 %t154, 0
  %t164 = sext i32 2147483647 to i64
  %t165 = icmp sgt i64 %t161, %t164
  %t166 = and i1 %t165, %t162  ; upper-bound check (non-null result)
  br i1 %t166, label %L32, label %L33, !prof !0
L32:
  br label %L29  ; catenation result upper bound exceeds index subtype
L33:
  %a.block.bytes.167 = add i64 %t154, 8  ; bounds and elements together
  %a.bounds.168 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.167)
  %a.data.169 = getelementptr i8, ptr %a.bounds.168, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.169, ptr %a.data.135, i64 %t147, i1 false)
  %t170 = getelementptr i8, ptr %a.data.169, i64 %t147
  call void @llvm.memcpy.p0.p0.i64(ptr %t170, ptr %a.data.141, i64 %t153, i1 false)
  %t171 = trunc i64 %t161 to i32
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  store i32 %t156, ptr %a1.first.addr.172
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  store i32 %t171, ptr %a1.last.addr.173
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %a.data.169, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr %a.bounds.168, 1
  %t176 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.175)
  call void @__ada_pend_message({ptr, ptr} %t176)
  %t177 = ptrtoint ptr @__exc.sparrow__http__routers__invalid_pattern to i64
  call void @__ada_raise(i64 %t177)  ; raise statement
  unreachable
  ; -- alternative #5 body (L25)
L25:
  ; [sparrow-http-routers.adb:59:13]
  ; RAISE sparrow__http__routers__invalid_pattern
  ; apply To_String (function)
  %t178 = getelementptr [19 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd4, 1
  %t181 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds.182 = extractvalue {ptr, ptr} %fat.180, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %a.data.187 = extractvalue {ptr, ptr} %fat.180, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %a.data.193 = extractvalue {ptr, ptr} %t181, 0
  %t194 = sext i32 %a1.first.184 to i64
  %t195 = sext i32 %a1.last.186 to i64
  %t196 = sub i64 %t195, %t194
  %t197 = add i64 %t196, 1
  %t198 = icmp sgt i64 %t194, %t195
  %t199 = select i1 %t198, i64 0, i64 %t197
  %t200 = sext i32 %a1.first.190 to i64
  %t201 = sext i32 %a1.last.192 to i64
  %t202 = sub i64 %t201, %t200
  %t203 = add i64 %t202, 1
  %t204 = icmp sgt i64 %t200, %t201
  %t205 = select i1 %t204, i64 0, i64 %t203
  %t206 = add i64 %t199, %t205
  %t207 = icmp eq i64 %t199, 0
  %t208 = select i1 %t207, i32 %a1.first.190, i32 %a1.first.184  ; result low (null-left → right's low)
  %t209 = sext i32 %t208 to i64
  %t210 = add i64 %t209, %t206
  %t211 = sub i64 %t210, 1  ; low + total_len - 1
  %t212 = sext i32 %a1.last.192 to i64
  %t213 = select i1 %t207, i64 %t212, i64 %t211  ; result high (null-left → right's high)
  %t214 = icmp ne i64 %t206, 0
  %t216 = sext i32 2147483647 to i64
  %t217 = icmp sgt i64 %t213, %t216
  %t218 = and i1 %t217, %t214  ; upper-bound check (non-null result)
  br i1 %t218, label %L34, label %L35, !prof !0
L34:
  br label %L29  ; catenation result upper bound exceeds index subtype
L35:
  %a.block.bytes.219 = add i64 %t206, 8  ; bounds and elements together
  %a.bounds.220 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.219)
  %a.data.221 = getelementptr i8, ptr %a.bounds.220, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.221, ptr %a.data.187, i64 %t199, i1 false)
  %t222 = getelementptr i8, ptr %a.data.221, i64 %t199
  call void @llvm.memcpy.p0.p0.i64(ptr %t222, ptr %a.data.193, i64 %t205, i1 false)
  %t223 = trunc i64 %t213 to i32
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  store i32 %t208, ptr %a1.first.addr.224
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  store i32 %t223, ptr %a1.last.addr.225
  %fat.data.226 = insertvalue {ptr, ptr} undef, ptr %a.data.221, 0
  %fat.227 = insertvalue {ptr, ptr} %fat.data.226, ptr %a.bounds.220, 1
  %t228 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.227)
  call void @__ada_pend_message({ptr, ptr} %t228)
  %t229 = ptrtoint ptr @__exc.sparrow__http__routers__invalid_pattern to i64
  call void @__ada_raise(i64 %t229)  ; raise statement
  unreachable
  ; -- alternative #6 body (L26)
L26:
  ; [sparrow-http-routers.adb:61:13]
  ; RAISE sparrow__http__routers__invalid_pattern
  ; apply To_String (function)
  %t230 = getelementptr [28 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.231 = insertvalue {ptr, ptr} undef, ptr %t230, 0
  %fat.232 = insertvalue {ptr, ptr} %fat.data.231, ptr @.bnd5, 1
  %t233 = load {ptr, ptr}, ptr %pattern_s12378
  %a.bounds.234 = extractvalue {ptr, ptr} %fat.232, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %a.data.239 = extractvalue {ptr, ptr} %fat.232, 0
  %a.bounds.240 = extractvalue {ptr, ptr} %t233, 1
  %a1.first.addr.241 = getelementptr inbounds i32, ptr %a.bounds.240, i32 0
  %a1.first.242 = load i32, ptr %a1.first.addr.241
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.240, i32 1
  %a1.last.244 = load i32, ptr %a1.last.addr.243
  %a.data.245 = extractvalue {ptr, ptr} %t233, 0
  %t246 = sext i32 %a1.first.236 to i64
  %t247 = sext i32 %a1.last.238 to i64
  %t248 = sub i64 %t247, %t246
  %t249 = add i64 %t248, 1
  %t250 = icmp sgt i64 %t246, %t247
  %t251 = select i1 %t250, i64 0, i64 %t249
  %t252 = sext i32 %a1.first.242 to i64
  %t253 = sext i32 %a1.last.244 to i64
  %t254 = sub i64 %t253, %t252
  %t255 = add i64 %t254, 1
  %t256 = icmp sgt i64 %t252, %t253
  %t257 = select i1 %t256, i64 0, i64 %t255
  %t258 = add i64 %t251, %t257
  %t259 = icmp eq i64 %t251, 0
  %t260 = select i1 %t259, i32 %a1.first.242, i32 %a1.first.236  ; result low (null-left → right's low)
  %t261 = sext i32 %t260 to i64
  %t262 = add i64 %t261, %t258
  %t263 = sub i64 %t262, 1  ; low + total_len - 1
  %t264 = sext i32 %a1.last.244 to i64
  %t265 = select i1 %t259, i64 %t264, i64 %t263  ; result high (null-left → right's high)
  %t266 = icmp ne i64 %t258, 0
  %t268 = sext i32 2147483647 to i64
  %t269 = icmp sgt i64 %t265, %t268
  %t270 = and i1 %t269, %t266  ; upper-bound check (non-null result)
  br i1 %t270, label %L36, label %L37, !prof !0
L36:
  br label %L29  ; catenation result upper bound exceeds index subtype
L37:
  %a.block.bytes.271 = add i64 %t258, 8  ; bounds and elements together
  %a.bounds.272 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.271)
  %a.data.273 = getelementptr i8, ptr %a.bounds.272, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.273, ptr %a.data.239, i64 %t251, i1 false)
  %t274 = getelementptr i8, ptr %a.data.273, i64 %t251
  call void @llvm.memcpy.p0.p0.i64(ptr %t274, ptr %a.data.245, i64 %t257, i1 false)
  %t275 = trunc i64 %t265 to i32
  %a1.first.addr.276 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  store i32 %t260, ptr %a1.first.addr.276
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  store i32 %t275, ptr %a1.last.addr.277
  %fat.data.278 = insertvalue {ptr, ptr} undef, ptr %a.data.273, 0
  %fat.279 = insertvalue {ptr, ptr} %fat.data.278, ptr %a.bounds.272, 1
  %t280 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.279)
  call void @__ada_pend_message({ptr, ptr} %t280)
  %t281 = ptrtoint ptr @__exc.sparrow__http__routers__invalid_pattern to i64
  call void @__ada_raise(i64 %t281)  ; raise statement
  unreachable
  ; -- END CASE (L20)
L20:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-http-routers.adb:65:4]
; ============================================================
define void @sparrow__http__routers__add_s2339947881(ptr nonnull noalias nocapture %p0, i8 %p1, {ptr, ptr} %p2, ptr nonnull readonly nocapture dereferenceable(40) %p3, i8 %p4, i8 %p5) {
entry:
  %verb_s12395 = alloca i8
  %pattern_s12396 = alloca {ptr, ptr}
  %run_s12398 = alloca i8
  %body_mode_s12399 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t278 = alloca [27 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L39, label %L38, !prof !1  ; stack extent probe
L38:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L39
L39:
  %this_s12394 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %verb_s12395
  store {ptr, ptr} %p2, ptr %pattern_s12396
  %action_s12397 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %run_s12398
  store i8 %p5, ptr %body_mode_s12399
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-routers.adb:73:7]
  ; CALL Check_Pattern
  ; apply Check_Pattern (procedure)
  %t7 = load {ptr, ptr}, ptr %pattern_s12396
  call void @sparrow__http__routers__check_pattern_s2428157781({ptr, ptr} %t7)
  ; [sparrow-http-routers.adb:74:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i8, ptr %body_mode_s12399, !range !8
  %t10 = icmp eq i8 %t8, 1
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check43
Landthen_check43:
  br i1 %t12, label %Landthen_right41, label %Landthen_done42
Landthen_right41:
  %t13 = load i8, ptr %run_s12398, !range !8
  %t15 = icmp eq i8 %t13, 0
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_merge44
Landthen_merge44:
  br label %Landthen_done42
Landthen_done42:
  %t18 = phi i1 [ false, %Landthen_check43 ], [ %t17, %Landthen_merge44 ]
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L45, label %L46  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L45:
  ; [sparrow-http-routers.adb:75:10]
  ; RAISE program_error
  ; apply To_String (function)
  %t21 = load {ptr, ptr}, ptr %pattern_s12396
  %t22 = getelementptr [60 x i8], ptr @.str6, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd6, 1
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %fat, 0
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = sext i32 %a1.first.33 to i64
  %t44 = sext i32 %a1.last.35 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t42, 0
  %t51 = select i1 %t50, i32 %a1.first.33, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = sext i32 %t51 to i64
  %t53 = add i64 %t52, %t49
  %t54 = sub i64 %t53, 1  ; low + total_len - 1
  %t55 = sext i32 %a1.last.35 to i64
  %t56 = select i1 %t50, i64 %t55, i64 %t54  ; result high (null-left → right's high)
  %t57 = icmp ne i64 %t49, 0
  %t59 = sext i32 2147483647 to i64
  %t60 = icmp sgt i64 %t56, %t59
  %t61 = and i1 %t60, %t57  ; upper-bound check (non-null result)
  br i1 %t61, label %L47, label %L48, !prof !0
L47:
  br label %L49
L49:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; catenation result upper bound exceeds index subtype
  unreachable
L48:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.64 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.65 = getelementptr i8, ptr %a.bounds.64, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.65, ptr %a.data, i64 %t42, i1 false)
  %t66 = getelementptr i8, ptr %a.data.65, i64 %t42
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr %a.data.36, i64 %t48, i1 false)
  %t67 = trunc i64 %t56 to i32
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  store i32 %t51, ptr %a1.first.addr.68
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  store i32 %t67, ptr %a1.last.addr.69
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %a.data.65, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr %a.bounds.64, 1
  %t72 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.71)
  call void @__ada_pend_message({ptr, ptr} %t72)
  %t73 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t73)  ; raise statement
  unreachable
L46:
  br label %L40
  ; -- END IF
L40:
  ; [sparrow-http-routers.adb:77:7]
  ; IF statement
  ; -- evaluate condition
  %t75 = getelementptr i8, ptr %this_s12394, i64 0
  %t76 = load i32, ptr %t75  ; instance discriminant
  %t77 = sext i32 %t76 to i64
  %t80 = add i64 0, 4
  %t83 = sext i64 1 to i128
  %t84 = sext i64 %t77 to i128
  %t85 = sub i128 %t84, %t83
  %t86 = add i128 %t85, 1
  %t87 = icmp sgt i128 %t83, %t84
  %t88 = select i1 %t87, i128 0, i128 %t86
  %t89 = trunc i128 %t88 to i64
  %t90 = mul i64 1, %t89
  %t91 = mul i64 %t90, 27  ; * element size
  %t92 = add i64 %t80, %t91
  %t93 = getelementptr i8, ptr %this_s12394, i64 %t92  ; placed field
  %t94 = load i32, ptr %t93  ; .Route_Total
  %t96 = getelementptr i8, ptr %this_s12394, i64 0  ; field
  %t97 = load i32, ptr %t96  ; .Capacity
  %t98 = icmp eq i32 %t94, %t97
  %t99 = zext i1 %t98 to i8
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L51, label %L52  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L51:
  ; [sparrow-http-routers.adb:78:10]
  ; RAISE sparrow__http__routers__too_many_routes
  %t101 = getelementptr [16 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd7, 1
  %t106 = getelementptr i8, ptr %this_s12394, i64 0  ; field
  %t107 = load i32, ptr %t106  ; .Capacity
  %t108 = sext i32 %t107 to i64
  %t109 = call {ptr, ptr} @__ada_integer_image(i64 %t108)  ; 'IMAGE
  %t110 = getelementptr [7 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %t110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd8, 1
  %a.bounds.113 = extractvalue {ptr, ptr} %fat.103, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %a.data.118 = extractvalue {ptr, ptr} %fat.103, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %t109, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %a.data.124 = extractvalue {ptr, ptr} %t109, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %fat.112, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %a.data.130 = extractvalue {ptr, ptr} %fat.112, 0
  %t131 = sext i32 %a1.first.115 to i64
  %t132 = sext i32 %a1.last.117 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = sext i32 %a1.first.121 to i64
  %t138 = sext i32 %a1.last.123 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = add i64 %t136, %t142
  %t144 = sext i32 %a1.first.127 to i64
  %t145 = sext i32 %a1.last.129 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = add i64 %t143, %t149
  %t151 = icmp eq i64 %t136, 0
  %t152 = select i1 %t151, i32 %a1.first.121, i32 %a1.first.115  ; result low (null-left → right's low)
  %t153 = icmp eq i64 %t143, 0
  %t154 = select i1 %t153, i32 %a1.first.127, i32 %t152  ; result low (null-left → right's low)
  %t155 = sext i32 %t154 to i64
  %t156 = add i64 %t155, %t150
  %t157 = sub i64 %t156, 1  ; low + total_len - 1
  %t158 = sext i32 %a1.last.129 to i64
  %t159 = select i1 %t153, i64 %t158, i64 %t157  ; result high (null-left → right's high)
  %t160 = icmp ne i64 %t150, 0
  %t162 = sext i32 2147483647 to i64
  %t163 = icmp sgt i64 %t159, %t162
  %t164 = and i1 %t163, %t160  ; upper-bound check (non-null result)
  br i1 %t164, label %L53, label %L54, !prof !0
L53:
  br label %L49  ; catenation result upper bound exceeds index subtype
L54:
  %a.block.bytes.165 = add i64 %t150, 8  ; bounds and elements together
  %a.bounds.166 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.165)
  %a.data.167 = getelementptr i8, ptr %a.bounds.166, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.167, ptr %a.data.118, i64 %t136, i1 false)
  %t168 = getelementptr i8, ptr %a.data.167, i64 %t136
  call void @llvm.memcpy.p0.p0.i64(ptr %t168, ptr %a.data.124, i64 %t142, i1 false)
  %t169 = add i64 %t136, %t142  ; past operand 2
  %t170 = getelementptr i8, ptr %a.data.167, i64 %t169
  call void @llvm.memcpy.p0.p0.i64(ptr %t170, ptr %a.data.130, i64 %t149, i1 false)
  %t171 = trunc i64 %t159 to i32
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  store i32 %t154, ptr %a1.first.addr.172
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.166, i32 1
  store i32 %t171, ptr %a1.last.addr.173
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %a.data.167, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr %a.bounds.166, 1
  call void @__ada_pend_message({ptr, ptr} %fat.175)
  %t176 = ptrtoint ptr @__exc.sparrow__http__routers__too_many_routes to i64
  call void @__ada_raise(i64 %t176)  ; raise statement
  unreachable
L52:
  br label %L50
  ; -- END IF
L50:
  ; [sparrow-http-routers.adb:80:7]
  ; ASSIGN .Route_Total :=
  %t178 = getelementptr i8, ptr %this_s12394, i64 0
  %t179 = load i32, ptr %t178  ; instance discriminant
  %t180 = sext i32 %t179 to i64
  %t183 = add i64 0, 4
  %t186 = sext i64 1 to i128
  %t187 = sext i64 %t180 to i128
  %t188 = sub i128 %t187, %t186
  %t189 = add i128 %t188, 1
  %t190 = icmp sgt i128 %t186, %t187
  %t191 = select i1 %t190, i128 0, i128 %t189
  %t192 = trunc i128 %t191 to i64
  %t193 = mul i64 1, %t192
  %t194 = mul i64 %t193, 27  ; * element size
  %t195 = add i64 %t183, %t194
  %t196 = getelementptr i8, ptr %this_s12394, i64 %t195  ; placed field
  %t198 = getelementptr i8, ptr %this_s12394, i64 0
  %t199 = load i32, ptr %t198  ; instance discriminant
  %t200 = sext i32 %t199 to i64
  %t203 = add i64 0, 4
  %t206 = sext i64 1 to i128
  %t207 = sext i64 %t200 to i128
  %t208 = sub i128 %t207, %t206
  %t209 = add i128 %t208, 1
  %t210 = icmp sgt i128 %t206, %t207
  %t211 = select i1 %t210, i128 0, i128 %t209
  %t212 = trunc i128 %t211 to i64
  %t213 = mul i64 1, %t212
  %t214 = mul i64 %t213, 27  ; * element size
  %t215 = add i64 %t203, %t214
  %t216 = getelementptr i8, ptr %this_s12394, i64 %t215  ; placed field
  %t217 = load i32, ptr %t216  ; .Route_Total
  %t218 = add i32 0, 1
  %t220 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t217, i32 %t218)
  %t221 = extractvalue {i32, i1} %t220, 0
  %t222 = extractvalue {i32, i1} %t220, 1
  br i1 %t222, label %L55, label %L56, !prof !0
L55:
  br label %L49  ; arithmetic overflow
L56:
  %t225 = icmp sge i32 %t221, 0
  %t226 = icmp sle i32 %t221, 2147483647
  %t227 = and i1 %t225, %t226
  br i1 %t227, label %L58, label %L57, !prof !1
L57:
  br label %L49  ; bound check
L58:
  store i32 %t221, ptr %t196  ; assignment
  ; [sparrow-http-routers.adb:81:7]
  ; ASSIGN indexed/slice :=
  %t229 = getelementptr i8, ptr %this_s12394, i64 4  ; field
  %t232 = getelementptr i8, ptr %this_s12394, i64 0  ; field
  %t233 = load i32, ptr %t232  ; .Capacity
  %a1.first.addr.234 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.234
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t233, ptr %a1.last.addr.235
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %t229, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr %a.bounds.slot, 1
  %a.data.238 = extractvalue {ptr, ptr} %fat.237, 0
  %a.bounds.239 = extractvalue {ptr, ptr} %fat.237, 1
  %a1.first.addr.240 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.241 = load i32, ptr %a1.first.addr.240
  %a1.last.addr.242 = getelementptr inbounds i32, ptr %a.bounds.239, i32 1
  %a1.last.243 = load i32, ptr %a1.last.addr.242
  %t245 = getelementptr i8, ptr %this_s12394, i64 0
  %t246 = load i32, ptr %t245  ; instance discriminant
  %t247 = sext i32 %t246 to i64
  %t250 = add i64 0, 4
  %t253 = sext i64 1 to i128
  %t254 = sext i64 %t247 to i128
  %t255 = sub i128 %t254, %t253
  %t256 = add i128 %t255, 1
  %t257 = icmp sgt i128 %t253, %t254
  %t258 = select i1 %t257, i128 0, i128 %t256
  %t259 = trunc i128 %t258 to i64
  %t260 = mul i64 1, %t259
  %t261 = mul i64 %t260, 27  ; * element size
  %t262 = add i64 %t250, %t261
  %t263 = getelementptr i8, ptr %this_s12394, i64 %t262  ; placed field
  %t264 = load i32, ptr %t263  ; .Route_Total
  %a.last = sext i32 %t264 to i64
  %t266 = sext i32 %a1.first.241 to i64
  %t267 = sext i32 %a1.last.243 to i64
  %index.offset = sub i64 %a.last, %t266  ; index - first
  %t269 = sub i64 %t267, %t266
  %t270 = add i64 %t269, 1
  %t271 = icmp slt i64 %t270, 1
  %index.room = select i1 %t271, i64 0, i64 %t270  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L59, label %L60, !prof !0
L59:
  br label %L49  ; index check failed
L60:
  %t274 = sext i32 %t264 to i64
  %t275 = sext i32 %a1.first.241 to i64
  %elt.offset = sub nsw i64 %t274, %t275  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data.238, i64 %elt.offset  ; &A (I) (composite component)
  %t279 = getelementptr i8, ptr %t278, i64 0  ; field
  %t280 = load i8, ptr %verb_s12395, !range !9
  store i8 %t280, ptr %t279
  %t281 = getelementptr i8, ptr %t278, i64 1  ; field
  %t282 = load {ptr, ptr}, ptr %pattern_s12396
  %a.bounds.283 = extractvalue {ptr, ptr} %t282, 1
  %a1.first.addr.284 = getelementptr inbounds i32, ptr %a.bounds.283, i32 0
  %a1.first.285 = load i32, ptr %a1.first.addr.284
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.283, i32 1
  %a1.last.287 = load i32, ptr %a1.last.addr.286
  %t288 = icmp sgt i32 %a1.first.285, %a1.last.287
  br i1 %t288, label %L61, label %L62
L62:
  %t291 = icmp sge i32 %a1.first.285, 1
  %t292 = icmp sle i32 %a1.first.285, 2147483647
  %t293 = and i1 %t291, %t292
  br i1 %t293, label %L64, label %L63, !prof !1
L63:
  br label %L49  ; bound check
L64:
  %t296 = icmp sge i32 %a1.last.287, 1
  %t297 = icmp sle i32 %a1.last.287, 2147483647
  %t298 = and i1 %t296, %t297
  br i1 %t298, label %L66, label %L65, !prof !1
L65:
  br label %L49  ; bound check
L66:
  br label %L61
L61:
  %t299 = sext i32 %a1.first.285 to i64
  %t300 = sext i32 %a1.last.287 to i64
  %t301 = sub i64 %t300, %t299
  %t302 = add i64 %t301, 1
  %t303 = icmp sgt i64 %t299, %t300
  %t304 = select i1 %t303, i64 0, i64 %t302
  %a.data.305 = extractvalue {ptr, ptr} %t282, 0
  %t306 = add i64 %t304, 8  ; the bounds lead the elements
  %t307 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t306)  ; collection pool
  %t308 = getelementptr i8, ptr %t307, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t308, ptr %a.data.305, i64 %t304, i1 false)
  %a1.first.addr.309 = getelementptr inbounds i32, ptr %t307, i32 0
  store i32 %a1.first.285, ptr %a1.first.addr.309
  %a1.last.addr.310 = getelementptr inbounds i32, ptr %t307, i32 1
  store i32 %a1.last.287, ptr %a1.last.addr.310
  %fat.data.311 = insertvalue {ptr, ptr} undef, ptr %t308, 0
  %fat.312 = insertvalue {ptr, ptr} %fat.data.311, ptr %t307, 1
  store {ptr, ptr} %fat.312, ptr %t281
  %t313 = getelementptr i8, ptr %t278, i64 17  ; field
  ; apply Keep (function)
  %t315 = call ptr @sparrow__http__routers__keep_s3752267852(ptr %action_s12397)
  store ptr %t315, ptr %t313
  %t316 = getelementptr i8, ptr %t278, i64 25  ; field
  %t317 = load i8, ptr %run_s12398, !range !8
  store i8 %t317, ptr %t316
  %t318 = getelementptr i8, ptr %t278, i64 26  ; field
  %t319 = load i8, ptr %body_mode_s12399, !range !8
  store i8 %t319, ptr %t318
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %t278, i64 27, i1 false)
  ; [sparrow-http-routers.adb:83:7]
  ; ASSIGN .Any_Streamed :=
  %t322 = getelementptr i8, ptr %this_s12394, i64 0
  %t323 = load i32, ptr %t322  ; instance discriminant
  %t324 = sext i32 %t323 to i64
  %t327 = add i64 0, 4
  %t330 = sext i64 1 to i128
  %t331 = sext i64 %t324 to i128
  %t332 = sub i128 %t331, %t330
  %t333 = add i128 %t332, 1
  %t334 = icmp sgt i128 %t330, %t331
  %t335 = select i1 %t334, i128 0, i128 %t333
  %t336 = trunc i128 %t335 to i64
  %t337 = mul i64 1, %t336
  %t338 = mul i64 %t337, 27  ; * element size
  %t339 = add i64 %t327, %t338
  %t341 = add i64 %t339, 4
  %t343 = add i64 %t341, 8
  %t345 = add i64 %t343, 1
  %t346 = getelementptr i8, ptr %this_s12394, i64 %t345  ; placed field
  %t348 = getelementptr i8, ptr %this_s12394, i64 0
  %t349 = load i32, ptr %t348  ; instance discriminant
  %t350 = sext i32 %t349 to i64
  %t353 = add i64 0, 4
  %t356 = sext i64 1 to i128
  %t357 = sext i64 %t350 to i128
  %t358 = sub i128 %t357, %t356
  %t359 = add i128 %t358, 1
  %t360 = icmp sgt i128 %t356, %t357
  %t361 = select i1 %t360, i128 0, i128 %t359
  %t362 = trunc i128 %t361 to i64
  %t363 = mul i64 1, %t362
  %t364 = mul i64 %t363, 27  ; * element size
  %t365 = add i64 %t353, %t364
  %t367 = add i64 %t365, 4
  %t369 = add i64 %t367, 8
  %t371 = add i64 %t369, 1
  %t372 = getelementptr i8, ptr %this_s12394, i64 %t371  ; placed field
  %t373 = load i8, ptr %t372  ; .Any_Streamed
  %t374 = icmp ne i8 %t373, 0
  br label %Lorelse_check69
Lorelse_check69:
  br i1 %t374, label %Lorelse_done68, label %Lorelse_right67
Lorelse_right67:
  %t375 = load i8, ptr %body_mode_s12399, !range !8
  %t377 = icmp eq i8 %t375, 1
  %t378 = zext i1 %t377 to i8
  %t379 = icmp ne i8 %t378, 0
  br label %Lorelse_merge70
Lorelse_merge70:
  br label %Lorelse_done68
Lorelse_done68:
  %t380 = phi i1 [ true, %Lorelse_check69 ], [ %t379, %Lorelse_merge70 ]
  %t381 = zext i1 %t380 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t381, ptr %t346  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-http-routers.adb:86:4]
; ============================================================
define void @sparrow__http__routers__add_s2938068683(ptr nonnull noalias nocapture %p0, i8 %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i8 %p4, i8 %p5) {
entry:
  %verb_s12401 = alloca i8
  %pattern_s12402 = alloca {ptr, ptr}
  %action_s12403 = alloca {ptr, ptr}
  %run_s12404 = alloca i8
  %body_mode_s12405 = alloca i8
  %t8 = alloca [40 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L72, label %L71, !prof !1  ; stack extent probe
L71:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L72
L72:
  %this_s12400 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %verb_s12401
  store {ptr, ptr} %p2, ptr %pattern_s12402
  store {ptr, ptr} %p3, ptr %action_s12403
  store i8 %p4, ptr %run_s12404
  store i8 %p5, ptr %body_mode_s12405
  ; [sparrow-http-routers.adb:94:7]
  ; CALL Add
  ; apply Add (procedure)
  %t6 = load i8, ptr %verb_s12401, !range !9
  %t7 = load {ptr, ptr}, ptr %pattern_s12402
  %t9 = getelementptr i8, ptr %t8, i64 0  ; field
  %t10 = load {ptr, ptr}, ptr %action_s12403
  store {ptr, ptr} %t10, ptr %t9
  %t11 = getelementptr i8, ptr %t8, i64 16  ; field
  %t12 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t12, ptr %t11
  %t13 = getelementptr i8, ptr %t8, i64 32  ; field
  store i64 0, ptr %t13
  %t15 = load i8, ptr %run_s12404, !range !8
  %t16 = load i8, ptr %body_mode_s12405, !range !8
  call void @sparrow__http__routers__add_s2339947881(ptr %this_s12400, i8 %t6, {ptr, ptr} %t7, ptr %t8, i8 %t15, i8 %t16)
  ret void
}


; ============================================================
; PROCEDURE Set_Fallback
  ; [sparrow-http-routers.adb:97:4]
; ============================================================
define void @sparrow__http__routers__set_fallback_s3014145126(ptr nonnull noalias nocapture %p0, ptr nonnull readonly nocapture dereferenceable(40) %p1, i8 %p2) {
entry:
  %run_s12408 = alloca i8
  %this_s12406 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %action_s12407 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %run_s12408
  ; [sparrow-http-routers.adb:99:7]
  ; ASSIGN .Fallback :=
  %t6 = getelementptr i8, ptr %this_s12406, i64 0
  %t7 = load i32, ptr %t6  ; instance discriminant
  %t8 = sext i32 %t7 to i64
  %t11 = add i64 0, 4
  %t14 = sext i64 1 to i128
  %t15 = sext i64 %t8 to i128
  %t16 = sub i128 %t15, %t14
  %t17 = add i128 %t16, 1
  %t18 = icmp sgt i128 %t14, %t15
  %t19 = select i1 %t18, i128 0, i128 %t17
  %t20 = trunc i128 %t19 to i64
  %t21 = mul i64 1, %t20
  %t22 = mul i64 %t21, 27  ; * element size
  %t23 = add i64 %t11, %t22
  %t25 = add i64 %t23, 4
  %t26 = getelementptr i8, ptr %this_s12406, i64 %t25  ; placed field
  ; apply Keep (function)
  %t28 = call ptr @sparrow__http__routers__keep_s3752267852(ptr %action_s12407)
  store ptr %t28, ptr %t26  ; assignment
  ; [sparrow-http-routers.adb:100:7]
  ; ASSIGN .Fallback_Run :=
  %t30 = getelementptr i8, ptr %this_s12406, i64 0
  %t31 = load i32, ptr %t30  ; instance discriminant
  %t32 = sext i32 %t31 to i64
  %t35 = add i64 0, 4
  %t38 = sext i64 1 to i128
  %t39 = sext i64 %t32 to i128
  %t40 = sub i128 %t39, %t38
  %t41 = add i128 %t40, 1
  %t42 = icmp sgt i128 %t38, %t39
  %t43 = select i1 %t42, i128 0, i128 %t41
  %t44 = trunc i128 %t43 to i64
  %t45 = mul i64 1, %t44
  %t46 = mul i64 %t45, 27  ; * element size
  %t47 = add i64 %t35, %t46
  %t49 = add i64 %t47, 4
  %t51 = add i64 %t49, 8
  %t52 = getelementptr i8, ptr %this_s12406, i64 %t51  ; placed field
  %t53 = load i8, ptr %run_s12408, !range !8
  ; bound check omitted: the operands confine the value to Placement
  store i8 %t53, ptr %t52  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Set_Fallback
  ; [sparrow-http-routers.adb:103:4]
; ============================================================
define void @sparrow__http__routers__set_fallback_s4262140548(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1, i8 %p2) {
entry:
  %action_s12410 = alloca {ptr, ptr}
  %run_s12411 = alloca i8
  %t6 = alloca [40 x i8]  ; record aggregate
  %this_s12409 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %action_s12410
  store i8 %p2, ptr %run_s12411
  ; [sparrow-http-routers.adb:104:7]
  ; CALL Set_Fallback
  ; apply Set_Fallback (procedure)
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %action_s12410
  store {ptr, ptr} %t8, ptr %t7
  %t9 = getelementptr i8, ptr %t6, i64 16  ; field
  %t10 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t10, ptr %t9
  %t11 = getelementptr i8, ptr %t6, i64 32  ; field
  store i64 0, ptr %t11
  %t13 = load i8, ptr %run_s12411, !range !8
  call void @sparrow__http__routers__set_fallback_s3014145126(ptr %this_s12409, ptr %t6, i8 %t13)
  ret void
}


; ============================================================
; PROCEDURE Capture
  ; [sparrow-http-routers.adb:109:4]
; ============================================================
define void @sparrow__http__routers__capture_s3564347186({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2, ptr nonnull noalias dereferenceable(1651) %p3) {
entry:
  %pattern_s12413 = alloca {ptr, ptr}
  %path_s12414 = alloca {ptr, ptr}
  %path_offset_s12415 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %captures_s12417 = alloca [8 x [16 x i8]], align 4
  %t9 = alloca i64  ; element index
  %count_s12418 = alloca i32
  %t26 = alloca i32  ; copy-in/copy-out temp
  %item__component_s12419 = alloca ptr  ; the component this iteration names
  %t35 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.75 = alloca { ptr, i64, i64 }
  %t82 = alloca [8 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L78, label %L77, !prof !1  ; stack extent probe
L77:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L78
L78:
  store {ptr, ptr} %p0, ptr %pattern_s12413
  store {ptr, ptr} %p1, ptr %path_s12414
  store i32 %p2, ptr %path_offset_s12415
  %request_s12416 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-routers.adb:110:7]
  ; VAR Captures : ptr
  %t7 = getelementptr i8, ptr %captures_s12417, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 128, i1 false)  ; defaults
  %t11 = icmp uge i64 0, 8
  br i1 %t11, label %L82, label %L79, !prof !5  ; -> loop.exit / loop.init
L79:
  store i64 0, ptr %t9
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L80
L80:
  %t13 = load i64, ptr %t9
  %t14 = mul i64 %t13, 16
  %t15 = getelementptr i8, ptr %t7, i64 %t14
  %t17 = getelementptr i8, ptr %t15, i64 0  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t17, ptr @sparrow__encoding__empty, i64 8, i1 false)  ; Name default memcpy
  %t19 = getelementptr i8, ptr %t15, i64 8  ; Value default
  call void @llvm.memcpy.p0.p0.i64(ptr %t19, ptr @sparrow__encoding__empty, i64 8, i1 false)  ; Value default memcpy
  br label %L81
L81:
  %t20 = add nuw i64 %t13, 1
  store i64 %t20, ptr %t9
  %t21 = icmp ult i64 %t20, 8
  br i1 %t21, label %L80, label %L82
L82:
  ; [sparrow-http-routers.adb:111:7]
  ; VAR Count : i32
  ; [sparrow-http-routers.adb:113:7]
  ; CALL Find_Captures
  ; apply Find_Captures (procedure)
  %t22 = load {ptr, ptr}, ptr %pattern_s12413
  %t23 = load {ptr, ptr}, ptr %path_s12414
  %t27 = load i32, ptr %count_s12418
  store i32 %t27, ptr %t26  ; copy-in
  call void @sparrow__http__route_patterns__find_captures_s3453090291({ptr, ptr} %t22, {ptr, ptr} %t23, ptr %captures_s12417, ptr %t26)
  %t28 = load i32, ptr %t26  ; copy-out
  %t31 = icmp sge i32 %t28, 0
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L84, label %L83, !prof !1
L83:
  br label %L85
L85:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; bound check
  unreachable
L84:
  store i32 %t28, ptr %count_s12418  ; OUT param copy-back
  ; [sparrow-http-routers.adb:114:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  ; apply Captures (symbol)
  %t37 = add i32 0, 1
  %t38 = load i32, ptr %count_s12418
  %t41 = icmp slt i32 %t37, 1
  %t42 = icmp sgt i32 %t37, 8
  %t43 = or i1 %t41, %t42
  %t44 = icmp slt i32 %t38, 1
  %t45 = or i1 %t43, %t44
  %t46 = icmp sgt i32 %t38, 8
  %t47 = or i1 %t45, %t46
  %t48 = icmp sle i32 %t37, %t38
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L86, label %L87, !prof !0
L86:
  br label %L85  ; slice bound outside array
L87:
  %t50 = sub i32 %t37, 1
  %slice.data = getelementptr inbounds [16 x i8], ptr %captures_s12417, i32 %t50  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t37, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t38, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first to i64
  %t64 = sext i32 %a1.last to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %Item.last = sub i64 %t68, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t68, 0
  br i1 %Item.none, label %L91, label %L88, !prof !5  ; -> loop.exit / loop.init
L88:
  store i64 0, ptr %t35
  %iteration.mark.72 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L89
L89:
  %t73 = load i64, ptr %t35
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %t73  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12419  ; the component this iteration names
  %ss.mark.entry.76 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.76, ptr %ss.mark.75
  ; [sparrow-http-routers.adb:115:10]
  ; CALL Add_Parameter
  ; apply Add_Parameter (procedure)
  ; apply Slice (function)
  %t78 = load {ptr, ptr}, ptr %pattern_s12413
  %t79 = load ptr, ptr %item__component_s12419  ; renamed address
  %t80 = getelementptr i8, ptr %t79, i64 0  ; field
  %t81 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t78, ptr %t80)
  %t83 = getelementptr i8, ptr %t82, i64 0  ; field
  %t84 = load ptr, ptr %item__component_s12419  ; renamed address
  %t85 = getelementptr i8, ptr %t84, i64 8  ; field
  %t86 = getelementptr i8, ptr %t85, i64 0  ; field
  %t87 = load i32, ptr %t86  ; .First
  %t88 = load i32, ptr %path_offset_s12415
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t87, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L92, label %L93, !prof !0
L92:
  br label %L85  ; arithmetic overflow
L93:
  store i32 %t91, ptr %t83
  %t93 = getelementptr i8, ptr %t82, i64 4  ; field
  %t94 = load ptr, ptr %item__component_s12419  ; renamed address
  %t95 = getelementptr i8, ptr %t94, i64 8  ; field
  %t96 = getelementptr i8, ptr %t95, i64 4  ; field
  %t97 = load i32, ptr %t96  ; .Last
  %t98 = load i32, ptr %path_offset_s12415
  %t100 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t97, i32 %t98)
  %t101 = extractvalue {i32, i1} %t100, 0
  %t102 = extractvalue {i32, i1} %t100, 1
  br i1 %t102, label %L94, label %L95, !prof !0
L94:
  br label %L85  ; arithmetic overflow
L95:
  store i32 %t101, ptr %t93
  call void @sparrow__http__requests__add_parameter_s3052421905(ptr %request_s12416, {ptr, ptr} %t81, ptr %t82)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.75
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L90
L90:
  %t104 = icmp eq i64 %t73, %Item.last
  br i1 %t104, label %L91, label %L96  ; -> loop.exit / loop.inc
L96:
  %t105 = add nsw i64 %t73, 1
  store i64 %t105, ptr %t35
  br label %L89
L91:
  %ss.mark.held.106 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.106)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Find
  ; [sparrow-http-routers.adb:125:4]
; ============================================================
define void @sparrow__http__routers__find_s3136807877(ptr nonnull readonly nocapture %p0, ptr nonnull noalias dereferenceable(1651) %p1, ptr nonnull noalias nocapture dereferenceable(15) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %path_s12424 = alloca {ptr, ptr}
  %verb_s12425 = alloca i8
  %t33 = alloca [15 x i8]  ; record aggregate
  %t99 = alloca [15 x i8]  ; record aggregate
  %index_s12426 = alloca i32  ; loop parameter
  %item__renamed_addr_s12427 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t252 = alloca [15 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L98, label %L97, !prof !1  ; stack extent probe
L97:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L98
L98:
  %this_s12421 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12422 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %result_s12423 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-routers.adb:126:7]
  ; CONST Path : {ptr, ptr}
  ; apply Path (function)
  %t8 = call {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr %request_s12422)
  store {ptr, ptr} %t8, ptr %path_s12424  ; the object IS the result
  ; [sparrow-http-routers.adb:127:7]
  ; CONST Verb : i8
  ; apply Verb (function)
  %t10 = call i8 @sparrow__http__requests__verb_s3552537293(ptr %request_s12422)
  ; bound check omitted: the operands confine the value to Method
  store i8 %t10, ptr %verb_s12425
  ; [sparrow-http-routers.adb:129:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %path_s12424
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t16 = add i32 0, 1
  %t17 = icmp slt i32 %a1.first, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Lorelse_check102
Lorelse_check102:
  br i1 %t19, label %Lorelse_done101, label %Lorelse_right100
Lorelse_right100:
  %t21 = load {ptr, ptr}, ptr %path_s12424
  %a.bounds.22 = extractvalue {ptr, ptr} %t21, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = icmp sgt i32 %a1.last, 2147483645
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_merge103
Lorelse_merge103:
  br label %Lorelse_done101
Lorelse_done101:
  %t29 = phi i1 [ true, %Lorelse_check102 ], [ %t28, %Lorelse_merge103 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L104, label %L105  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L104:
  ; [sparrow-http-routers.adb:130:10]
  ; ASSIGN Result :=
  %t34 = getelementptr i8, ptr %t33, i64 0  ; field
  %t36 = getelementptr i8, ptr %this_s12421, i64 0
  %t37 = load i32, ptr %t36  ; instance discriminant
  %t38 = sext i32 %t37 to i64
  %t41 = add i64 0, 4
  %t44 = sext i64 1 to i128
  %t45 = sext i64 %t38 to i128
  %t46 = sub i128 %t45, %t44
  %t47 = add i128 %t46, 1
  %t48 = icmp sgt i128 %t44, %t45
  %t49 = select i1 %t48, i128 0, i128 %t47
  %t50 = trunc i128 %t49 to i64
  %t51 = mul i64 1, %t50
  %t52 = mul i64 %t51, 27  ; * element size
  %t53 = add i64 %t41, %t52
  %t55 = add i64 %t53, 4
  %t56 = getelementptr i8, ptr %this_s12421, i64 %t55  ; placed field
  %t57 = load ptr, ptr %t56  ; .Fallback
  store ptr %t57, ptr %t34
  %t58 = getelementptr i8, ptr %t33, i64 8  ; field
  %t60 = getelementptr i8, ptr %this_s12421, i64 0
  %t61 = load i32, ptr %t60  ; instance discriminant
  %t62 = sext i32 %t61 to i64
  %t65 = add i64 0, 4
  %t68 = sext i64 1 to i128
  %t69 = sext i64 %t62 to i128
  %t70 = sub i128 %t69, %t68
  %t71 = add i128 %t70, 1
  %t72 = icmp sgt i128 %t68, %t69
  %t73 = select i1 %t72, i128 0, i128 %t71
  %t74 = trunc i128 %t73 to i64
  %t75 = mul i64 1, %t74
  %t76 = mul i64 %t75, 27  ; * element size
  %t77 = add i64 %t65, %t76
  %t79 = add i64 %t77, 4
  %t81 = add i64 %t79, 8
  %t82 = getelementptr i8, ptr %this_s12421, i64 %t81  ; placed field
  %t83 = load i8, ptr %t82  ; .Fallback_Run
  store i8 %t83, ptr %t58
  %t84 = getelementptr i8, ptr %t33, i64 9  ; field
  store i8 0, ptr %t84
  %t86 = getelementptr i8, ptr %t33, i64 10  ; field
  %t87 = add i32 0, 0
  %t90 = icmp sge i32 %t87, 0
  %t91 = icmp sle i32 %t87, 2147483647
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L107, label %L106, !prof !1
L106:
  br label %L108
L108:
  %t93 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t93)  ; bound check
  unreachable
L107:
  store i32 %t87, ptr %t86
  %t94 = getelementptr i8, ptr %t33, i64 14  ; field
  store i8 0, ptr %t94
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12423, ptr %t33, i64 15, i1 false)
  ; [sparrow-http-routers.adb:132:10]
  ; RETURN from Find
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L105:
  br label %L99
  ; -- END IF
L99:
  ; [sparrow-http-routers.adb:134:7]
  ; ASSIGN Result :=
  %t100 = getelementptr i8, ptr %t99, i64 0  ; field
  %t102 = getelementptr i8, ptr %this_s12421, i64 0
  %t103 = load i32, ptr %t102  ; instance discriminant
  %t104 = sext i32 %t103 to i64
  %t107 = add i64 0, 4
  %t110 = sext i64 1 to i128
  %t111 = sext i64 %t104 to i128
  %t112 = sub i128 %t111, %t110
  %t113 = add i128 %t112, 1
  %t114 = icmp sgt i128 %t110, %t111
  %t115 = select i1 %t114, i128 0, i128 %t113
  %t116 = trunc i128 %t115 to i64
  %t117 = mul i64 1, %t116
  %t118 = mul i64 %t117, 27  ; * element size
  %t119 = add i64 %t107, %t118
  %t121 = add i64 %t119, 4
  %t122 = getelementptr i8, ptr %this_s12421, i64 %t121  ; placed field
  %t123 = load ptr, ptr %t122  ; .Fallback
  store ptr %t123, ptr %t100
  %t124 = getelementptr i8, ptr %t99, i64 8  ; field
  %t126 = getelementptr i8, ptr %this_s12421, i64 0
  %t127 = load i32, ptr %t126  ; instance discriminant
  %t128 = sext i32 %t127 to i64
  %t131 = add i64 0, 4
  %t134 = sext i64 1 to i128
  %t135 = sext i64 %t128 to i128
  %t136 = sub i128 %t135, %t134
  %t137 = add i128 %t136, 1
  %t138 = icmp sgt i128 %t134, %t135
  %t139 = select i1 %t138, i128 0, i128 %t137
  %t140 = trunc i128 %t139 to i64
  %t141 = mul i64 1, %t140
  %t142 = mul i64 %t141, 27  ; * element size
  %t143 = add i64 %t131, %t142
  %t145 = add i64 %t143, 4
  %t147 = add i64 %t145, 8
  %t148 = getelementptr i8, ptr %this_s12421, i64 %t147  ; placed field
  %t149 = load i8, ptr %t148  ; .Fallback_Run
  store i8 %t149, ptr %t124
  %t150 = getelementptr i8, ptr %t99, i64 9  ; field
  store i8 0, ptr %t150
  %t152 = getelementptr i8, ptr %t99, i64 10  ; field
  %t153 = add i32 0, 0
  %t156 = icmp sge i32 %t153, 0
  %t157 = icmp sle i32 %t153, 2147483647
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L110, label %L109, !prof !1
L109:
  br label %L108  ; bound check
L110:
  store i32 %t153, ptr %t152
  %t159 = getelementptr i8, ptr %t99, i64 14  ; field
  store i8 0, ptr %t159
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12423, ptr %t99, i64 15, i1 false)
  ; [sparrow-http-routers.adb:136:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t162 = add i32 0, 1
  %t164 = getelementptr i8, ptr %this_s12421, i64 0
  %t165 = load i32, ptr %t164  ; instance discriminant
  %t166 = sext i32 %t165 to i64
  %t169 = add i64 0, 4
  %t172 = sext i64 1 to i128
  %t173 = sext i64 %t166 to i128
  %t174 = sub i128 %t173, %t172
  %t175 = add i128 %t174, 1
  %t176 = icmp sgt i128 %t172, %t173
  %t177 = select i1 %t176, i128 0, i128 %t175
  %t178 = trunc i128 %t177 to i64
  %t179 = mul i64 1, %t178
  %t180 = mul i64 %t179, 27  ; * element size
  %t181 = add i64 %t169, %t180
  %t182 = getelementptr i8, ptr %this_s12421, i64 %t181  ; placed field
  %t183 = load i32, ptr %t182  ; .Route_Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t162, %t183
  br i1 %Index.range.null, label %L114, label %L111, !prof !5  ; -> loop.exit / loop.init
L111:
  store i32 %t162, ptr %index_s12426
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L112
L112:
  %t186 = load i32, ptr %index_s12426
  ; [sparrow-http-routers.adb:137:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t188 = getelementptr i8, ptr %this_s12421, i64 4  ; field
  %t191 = getelementptr i8, ptr %this_s12421, i64 0  ; field
  %t192 = load i32, ptr %t191  ; .Capacity
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.193
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t192, ptr %a1.last.addr.194
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t188, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = load i32, ptr %index_s12426, !range !10
  %a.last = sext i32 %t203 to i64
  %t205 = sext i32 %a1.first.200 to i64
  %t206 = sext i32 %a1.last.202 to i64
  %index.offset = sub i64 %a.last, %t205  ; index - first
  %t208 = sub i64 %t206, %t205
  %t209 = add i64 %t208, 1
  %t210 = icmp slt i64 %t209, 1
  %index.room = select i1 %t210, i64 0, i64 %t209  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L115, label %L116, !prof !0
L115:
  br label %L108  ; index check failed
L116:
  %t213 = sext i32 %t203 to i64
  %t214 = sext i32 %a1.first.200 to i64
  %elt.offset = sub nsw i64 %t213, %t214  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12427
  ; [sparrow-http-routers.adb:140:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Matches (function)
  %t217 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t218 = getelementptr i8, ptr %t217, i64 1  ; field
  %t219 = load {ptr, ptr}, ptr %t218  ; .Pattern
  %a.data.221 = extractvalue {ptr, ptr} %t219, 0
  %t222 = icmp eq ptr %a.data.221, null
  br i1 %t222, label %L118, label %L119, !prof !0
L118:
  br label %L108  ; access check (null dereference)
L119:
  %t223 = load {ptr, ptr}, ptr %path_s12424
  %t224 = call i8 @sparrow__http__route_patterns__matches_s3429916118({ptr, ptr} %t219, {ptr, ptr} %t223)
  %t225 = icmp ne i8 %t224, 0
  br i1 %t225, label %L120, label %L121  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L120:
  ; [sparrow-http-routers.adb:142:16]
  ; IF statement
  ; -- evaluate condition
  %t226 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t227 = getelementptr i8, ptr %t226, i64 0  ; field
  %t228 = load i8, ptr %t227  ; .Verb
  %t229 = load i8, ptr %verb_s12425, !range !9
  %t230 = icmp eq i8 %t228, %t229
  %t231 = zext i1 %t230 to i8
  %t232 = icmp ne i8 %t231, 0
  br label %Lorelse_check125
Lorelse_check125:
  br i1 %t232, label %Lorelse_done124, label %Lorelse_right123
Lorelse_right123:
  %t233 = load i8, ptr %verb_s12425, !range !9
  %t235 = icmp eq i8 %t233, 1
  %t236 = zext i1 %t235 to i8
  %t237 = icmp ne i8 %t236, 0
  br label %Landthen_check128
Landthen_check128:
  br i1 %t237, label %Landthen_right126, label %Landthen_done127
Landthen_right126:
  %t238 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t239 = getelementptr i8, ptr %t238, i64 0  ; field
  %t240 = load i8, ptr %t239  ; .Verb
  %t242 = icmp eq i8 %t240, 0
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br label %Landthen_merge129
Landthen_merge129:
  br label %Landthen_done127
Landthen_done127:
  %t245 = phi i1 [ false, %Landthen_check128 ], [ %t244, %Landthen_merge129 ]
  %t246 = zext i1 %t245 to i8
  %t247 = icmp ne i8 %t246, 0
  br label %Lorelse_merge130
Lorelse_merge130:
  br label %Lorelse_done124
Lorelse_done124:
  %t248 = phi i1 [ true, %Lorelse_check125 ], [ %t247, %Lorelse_merge130 ]
  %t249 = zext i1 %t248 to i8
  %t250 = icmp ne i8 %t249, 0
  br i1 %t250, label %L131, label %L132  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L131:
  ; [sparrow-http-routers.adb:143:19]
  ; ASSIGN Result :=
  %t253 = getelementptr i8, ptr %t252, i64 0  ; field
  %t254 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t255 = getelementptr i8, ptr %t254, i64 17  ; field
  %t256 = load ptr, ptr %t255  ; .Action
  store ptr %t256, ptr %t253
  %t257 = getelementptr i8, ptr %t252, i64 8  ; field
  %t258 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t259 = getelementptr i8, ptr %t258, i64 25  ; field
  %t260 = load i8, ptr %t259  ; .Run
  store i8 %t260, ptr %t257
  %t261 = getelementptr i8, ptr %t252, i64 9  ; field
  store i8 1, ptr %t261
  %t263 = getelementptr i8, ptr %t252, i64 10  ; field
  %t264 = load i32, ptr %index_s12426, !range !10
  store i32 %t264, ptr %t263
  %t265 = getelementptr i8, ptr %t252, i64 14  ; field
  %t266 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t267 = getelementptr i8, ptr %t266, i64 26  ; field
  %t268 = load i8, ptr %t267  ; .Mode
  store i8 %t268, ptr %t265
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12423, ptr %t252, i64 15, i1 false)
  ; [sparrow-http-routers.adb:146:19]
  ; CALL Capture
  ; apply Capture (procedure)
  %t270 = load ptr, ptr %item__renamed_addr_s12427  ; renamed address
  %t271 = getelementptr i8, ptr %t270, i64 1  ; field
  %t272 = load {ptr, ptr}, ptr %t271  ; .Pattern
  %a.data.274 = extractvalue {ptr, ptr} %t272, 0
  %t275 = icmp eq ptr %a.data.274, null
  br i1 %t275, label %L133, label %L134, !prof !0
L133:
  br label %L108  ; access check (null dereference)
L134:
  %t276 = load {ptr, ptr}, ptr %path_s12424
  ; apply Path_First (function)
  %t278 = call i32 @sparrow__http__requests__path_first_s4013837098(ptr %request_s12422)
  %t280 = load {ptr, ptr}, ptr %path_s12424
  %a.bounds.281 = extractvalue {ptr, ptr} %t280, 1
  %a1.first.addr.282 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  %a1.first.283 = load i32, ptr %a1.first.addr.282
  %t285 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t278, i32 %a1.first.283)
  %t286 = extractvalue {i32, i1} %t285, 0
  %t287 = extractvalue {i32, i1} %t285, 1
  br i1 %t287, label %L135, label %L136, !prof !0
L135:
  br label %L108  ; arithmetic overflow
L136:
  call void @sparrow__http__routers__capture_s3564347186({ptr, ptr} %t272, {ptr, ptr} %t276, i32 %t286, ptr %request_s12422)
  ; [sparrow-http-routers.adb:147:19]
  ; RETURN from Find
  %ss.mark.held.289 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.289)  ; leaving every secondary stack master
  ret void
L132:
  br label %L122
  ; -- END IF
L122:
  ; [sparrow-http-routers.adb:149:16]
  ; ASSIGN .Path_Matched :=
  %t291 = getelementptr i8, ptr %result_s12423, i64 9  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t291  ; assignment
  br label %L117
L121:
  br label %L117
  ; -- END IF
L117:
  br label %L113
L113:
  %Index.at.last = icmp eq i32 %t186, %t183
  br i1 %Index.at.last, label %L114, label %L137  ; -> loop.exit / loop.inc
L137:
  %t294 = add nsw i32 %t186, 1
  store i32 %t294, ptr %index_s12426
  br label %L112
L114:
  %ss.mark.held.295 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.295)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Has_Streamed_Body
  ; [sparrow-http-routers.adb:155:4]
; ============================================================
define i8 @sparrow__http__routers__has_streamed_body_s2305244708(ptr nonnull readonly nocapture %p0) inlinehint nounwind uwtable {
entry:
  %this_s12429 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:155:70]
  ; RETURN from Has_Streamed_Body
  %t6 = getelementptr i8, ptr %this_s12429, i64 0
  %t7 = load i32, ptr %t6  ; instance discriminant
  %t8 = sext i32 %t7 to i64
  %t11 = add i64 0, 4
  %t14 = sext i64 1 to i128
  %t15 = sext i64 %t8 to i128
  %t16 = sub i128 %t15, %t14
  %t17 = add i128 %t16, 1
  %t18 = icmp sgt i128 %t14, %t15
  %t19 = select i1 %t18, i128 0, i128 %t17
  %t20 = trunc i128 %t19 to i64
  %t21 = mul i64 1, %t20
  %t22 = mul i64 %t21, 27  ; * element size
  %t23 = add i64 %t11, %t22
  %t25 = add i64 %t23, 4
  %t27 = add i64 %t25, 8
  %t29 = add i64 %t27, 1
  %t30 = getelementptr i8, ptr %this_s12429, i64 %t29  ; placed field
  %t31 = load i8, ptr %t30  ; .Any_Streamed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t31
}


; ============================================================
; FUNCTION Route_Count
  ; [sparrow-http-routers.adb:157:4]
; ============================================================
define i32 @sparrow__http__routers__route_count_s3933725122(ptr nonnull readonly nocapture %p0) inlinehint nounwind uwtable {
entry:
  %this_s12430 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:157:64]
  ; RETURN from Route_Count
  %t6 = getelementptr i8, ptr %this_s12430, i64 0
  %t7 = load i32, ptr %t6  ; instance discriminant
  %t8 = sext i32 %t7 to i64
  %t11 = add i64 0, 4
  %t14 = sext i64 1 to i128
  %t15 = sext i64 %t8 to i128
  %t16 = sub i128 %t15, %t14
  %t17 = add i128 %t16, 1
  %t18 = icmp sgt i128 %t14, %t15
  %t19 = select i1 %t18, i128 0, i128 %t17
  %t20 = trunc i128 %t19 to i64
  %t21 = mul i64 1, %t20
  %t22 = mul i64 %t21, 27  ; * element size
  %t23 = add i64 %t11, %t22
  %t24 = getelementptr i8, ptr %this_s12430, i64 %t23  ; placed field
  %t25 = load i32, ptr %t24  ; .Route_Total
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t25
}


; ============================================================
; FUNCTION Pattern
  ; [sparrow-http-routers.adb:158:4]
; ============================================================
define {ptr, ptr} @sparrow__http__routers__pattern_s3390576884(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %index_s12432 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12431 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12432
  ; [sparrow-http-routers.adb:158:97]
  ; RETURN from Pattern
  %t6 = getelementptr i8, ptr %this_s12431, i64 4  ; field
  %t9 = getelementptr i8, ptr %this_s12431, i64 0  ; field
  %t10 = load i32, ptr %t9  ; .Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.19
  %t21 = load i32, ptr %index_s12432, !range !11
  %a.last = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t23  ; index - first
  %t26 = sub i64 %t24, %t23
  %t27 = add i64 %t26, 1
  %t28 = icmp slt i64 %t27, 1
  %index.room = select i1 %t28, i64 0, i64 %t27  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L144, label %L145, !prof !0
L144:
  br label %L146
L146:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; index check failed
  unreachable
L145:
  %t32 = sext i32 %t21 to i64
  %t33 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t32, %t33  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  %t37 = load {ptr, ptr}, ptr %t36  ; .Pattern
  %a.data.39 = extractvalue {ptr, ptr} %t37, 0
  %t40 = icmp eq ptr %a.data.39, null
  br i1 %t40, label %L147, label %L148, !prof !0
L147:
  br label %L146  ; access check (null dereference)
L148:
  %a.data.41 = extractvalue {ptr, ptr} %t37, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = sext i32 %a1.first.44 to i64
  %t48 = sext i32 %a1.last.46 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = mul i64 %t52, 1
  %a.block.bytes = add i64 %t53, 8  ; bounds and elements together
  %a.bounds.55 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.56 = getelementptr i8, ptr %a.bounds.55, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.55, ptr %a.bounds.42, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.56, ptr %a.data.41, i64 %t53, i1 false)
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %a.data.56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr %a.bounds.55, 1
  ret {ptr, ptr} %fat.58
}


; ============================================================
; FUNCTION Verb
  ; [sparrow-http-routers.adb:159:4]
; ============================================================
define i8 @sparrow__http__routers__verb_s2360999472(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %index_s12434 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12433 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12434
  ; [sparrow-http-routers.adb:159:89]
  ; RETURN from Verb
  %t6 = getelementptr i8, ptr %this_s12433, i64 4  ; field
  %t9 = getelementptr i8, ptr %this_s12433, i64 0  ; field
  %t10 = load i32, ptr %t9  ; .Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.19
  %t21 = load i32, ptr %index_s12434, !range !11
  %a.last = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t23  ; index - first
  %t26 = sub i64 %t24, %t23
  %t27 = add i64 %t26, 1
  %t28 = icmp slt i64 %t27, 1
  %index.room = select i1 %t28, i64 0, i64 %t27  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L151, label %L152, !prof !0
L151:
  br label %L153
L153:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; index check failed
  unreachable
L152:
  %t32 = sext i32 %t21 to i64
  %t33 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t32, %t33  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t36 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t37 = load i8, ptr %t36  ; .Verb
  ; bound check omitted: the operands confine the value to Method
  ret i8 %t37
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-http-routers.adb:161:4]
; ============================================================
define void @sparrow__http__routers__free_s3336129581(ptr nonnull noalias %p0) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %owned_s12440 = alloca ptr, align 8
  %item__component_s12441 = alloca ptr  ; the component this iteration names
  %t5 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.56 = alloca [2 x i32]  ; bounds for 1 dims
  %t81 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t87 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t122 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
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
  ; Frame for nested function access
  %this_s12435 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:164:7]
  ; VAR Owned : ptr
  store ptr null, ptr %owned_s12440  ; default null
  ; [sparrow-http-routers.adb:166:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t7 = getelementptr i8, ptr %this_s12435, i64 4  ; field
  %t10 = getelementptr i8, ptr %this_s12435, i64 0  ; field
  %t11 = load i32, ptr %t10  ; .Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t11, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.20
  %t22 = add i32 0, 1
  %t24 = getelementptr i8, ptr %this_s12435, i64 0
  %t25 = load i32, ptr %t24  ; instance discriminant
  %t26 = sext i32 %t25 to i64
  %t29 = add i64 0, 4
  %t32 = sext i64 1 to i128
  %t33 = sext i64 %t26 to i128
  %t34 = sub i128 %t33, %t32
  %t35 = add i128 %t34, 1
  %t36 = icmp sgt i128 %t32, %t33
  %t37 = select i1 %t36, i128 0, i128 %t35
  %t38 = trunc i128 %t37 to i64
  %t39 = mul i64 1, %t38
  %t40 = mul i64 %t39, 27  ; * element size
  %t41 = add i64 %t29, %t40
  %t42 = getelementptr i8, ptr %this_s12435, i64 %t41  ; placed field
  %t43 = load i32, ptr %t42  ; .Route_Total
  %t44 = icmp slt i32 %t22, %a1.first
  %t45 = icmp sgt i32 %t22, %a1.last
  %t46 = or i1 %t44, %t45
  %t47 = icmp slt i32 %t43, %a1.first
  %t48 = or i1 %t46, %t47
  %t49 = icmp sgt i32 %t43, %a1.last
  %t50 = or i1 %t48, %t49
  %t51 = icmp sle i32 %t22, %t43
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L156, label %L157, !prof !0
L156:
  br label %L158
L158:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; slice bound outside array
  unreachable
L157:
  %t54 = sub i32 %t22, %a1.first
  %slice.data = getelementptr inbounds [27 x i8], ptr %a.data, i32 %t54  ; &A (slice'FIRST)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot.56, i32 0
  store i32 %t22, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot.56, i32 1
  store i32 %t43, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %a.bounds.slot.56, 1
  %a.data.61 = extractvalue {ptr, ptr} %fat.60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %fat.60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = sext i32 %a1.first.64 to i64
  %t68 = sext i32 %a1.last.66 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %Item.last = sub i64 %t72, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t72, 0
  br i1 %Item.none, label %L162, label %L159, !prof !5  ; -> loop.exit / loop.init
L159:
  store i64 0, ptr %t5
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L160
L160:
  %t77 = load i64, ptr %t5
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data.61, i64 %t77  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12441  ; the component this iteration names
  ; [sparrow-http-routers.adb:167:10]
  ; CALL Free
  ; apply Free (procedure)
  %t79 = load ptr, ptr %item__component_s12441  ; renamed address
  %t80 = getelementptr i8, ptr %t79, i64 1  ; field
  %t82 = load {ptr, ptr}, ptr %t80
  store {ptr, ptr} %t82, ptr %t81  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t81)
  %t83 = load {ptr, ptr}, ptr %t81  ; copy-out
  store {ptr, ptr} %t83, ptr %t80  ; OUT param copy-back
  ; [sparrow-http-routers.adb:168:10]
  ; ASSIGN Owned :=
  ; apply To_Owned (function)
  %t84 = load ptr, ptr %item__component_s12441  ; renamed address
  %t85 = getelementptr i8, ptr %t84, i64 17  ; field
  %t86 = load ptr, ptr %t85  ; .Action
  store ptr %t86, ptr %t87  ; UC src
  %t88 = load ptr, ptr %t87  ; UC dst
  store ptr %t88, ptr %owned_s12440  ; assignment
  ; [sparrow-http-routers.adb:169:10]
  ; CALL Release
  ; apply Release (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t91 = load ptr, ptr %owned_s12440
  %t92 = icmp eq ptr %t91, null
  br i1 %t92, label %L163, label %L164
L164:
  %t93 = add i64 0, 40  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__routers__owned_route, ptr %t91, i64 %t93)
  br label %L163
L163:
  store ptr null, ptr %owned_s12440
  ; [sparrow-http-routers.adb:170:10]
  ; ASSIGN .Action :=
  %t94 = load ptr, ptr %item__component_s12441  ; renamed address
  %t95 = getelementptr i8, ptr %t94, i64 17  ; field
  %t96 = inttoptr i64 0 to ptr
  store ptr %t96, ptr %t95  ; assignment
  br label %L161
L161:
  %t97 = icmp eq i64 %t77, %Item.last
  br i1 %t97, label %L162, label %L165  ; -> loop.exit / loop.inc
L165:
  %t98 = add nsw i64 %t77, 1
  store i64 %t98, ptr %t5
  br label %L160
L162:
  ; [sparrow-http-routers.adb:172:7]
  ; ASSIGN Owned :=
  ; apply To_Owned (function)
  %t100 = getelementptr i8, ptr %this_s12435, i64 0
  %t101 = load i32, ptr %t100  ; instance discriminant
  %t102 = sext i32 %t101 to i64
  %t105 = add i64 0, 4
  %t108 = sext i64 1 to i128
  %t109 = sext i64 %t102 to i128
  %t110 = sub i128 %t109, %t108
  %t111 = add i128 %t110, 1
  %t112 = icmp sgt i128 %t108, %t109
  %t113 = select i1 %t112, i128 0, i128 %t111
  %t114 = trunc i128 %t113 to i64
  %t115 = mul i64 1, %t114
  %t116 = mul i64 %t115, 27  ; * element size
  %t117 = add i64 %t105, %t116
  %t119 = add i64 %t117, 4
  %t120 = getelementptr i8, ptr %this_s12435, i64 %t119  ; placed field
  %t121 = load ptr, ptr %t120  ; .Fallback
  store ptr %t121, ptr %t122  ; UC src
  %t123 = load ptr, ptr %t122  ; UC dst
  store ptr %t123, ptr %owned_s12440  ; assignment
  ; [sparrow-http-routers.adb:173:7]
  ; CALL Release
  ; apply Release (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t126 = load ptr, ptr %owned_s12440
  %t127 = icmp eq ptr %t126, null
  br i1 %t127, label %L166, label %L167
L167:
  %t128 = add i64 0, 40  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__routers__owned_route, ptr %t126, i64 %t128)
  br label %L166
L166:
  store ptr null, ptr %owned_s12440
  ; [sparrow-http-routers.adb:174:7]
  ; ASSIGN .Fallback :=
  %t130 = getelementptr i8, ptr %this_s12435, i64 0
  %t131 = load i32, ptr %t130  ; instance discriminant
  %t132 = sext i32 %t131 to i64
  %t135 = add i64 0, 4
  %t138 = sext i64 1 to i128
  %t139 = sext i64 %t132 to i128
  %t140 = sub i128 %t139, %t138
  %t141 = add i128 %t140, 1
  %t142 = icmp sgt i128 %t138, %t139
  %t143 = select i1 %t142, i128 0, i128 %t141
  %t144 = trunc i128 %t143 to i64
  %t145 = mul i64 1, %t144
  %t146 = mul i64 %t145, 27  ; * element size
  %t147 = add i64 %t135, %t146
  %t149 = add i64 %t147, 4
  %t150 = getelementptr i8, ptr %this_s12435, i64 %t149  ; placed field
  %t151 = inttoptr i64 0 to ptr
  store ptr %t151, ptr %t150  ; assignment
  ; [sparrow-http-routers.adb:175:7]
  ; ASSIGN .Route_Total :=
  %t153 = getelementptr i8, ptr %this_s12435, i64 0
  %t154 = load i32, ptr %t153  ; instance discriminant
  %t155 = sext i32 %t154 to i64
  %t158 = add i64 0, 4
  %t161 = sext i64 1 to i128
  %t162 = sext i64 %t155 to i128
  %t163 = sub i128 %t162, %t161
  %t164 = add i128 %t163, 1
  %t165 = icmp sgt i128 %t161, %t162
  %t166 = select i1 %t165, i128 0, i128 %t164
  %t167 = trunc i128 %t166 to i64
  %t168 = mul i64 1, %t167
  %t169 = mul i64 %t168, 27  ; * element size
  %t170 = add i64 %t158, %t169
  %t171 = getelementptr i8, ptr %this_s12435, i64 %t170  ; placed field
  %t172 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t172, ptr %t171  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__http__routers___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__routers__handle_s4241686456.elab  ; Handle body elaborated
  store i1 true, ptr @sparrow__http__routers__object_routes.elab  ; Object_Routes body elaborated
  store i1 true, ptr @sparrow__http__routers__add_s2339947881.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__http__routers__add_s2938068683.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__http__routers__set_fallback_s3014145126.elab  ; Set_Fallback body elaborated
  store i1 true, ptr @sparrow__http__routers__set_fallback_s4262140548.elab  ; Set_Fallback body elaborated
  store i1 true, ptr @sparrow__http__routers__find_s3136807877.elab  ; Find body elaborated
  store i1 true, ptr @sparrow__http__routers__has_streamed_body_s2305244708.elab  ; Has_Streamed_Body body elaborated
  store i1 true, ptr @sparrow__http__routers__route_count_s3933725122.elab  ; Route_Count body elaborated
  store i1 true, ptr @sparrow__http__routers__pattern_s3390576884.elab  ; Pattern body elaborated
  store i1 true, ptr @sparrow__http__routers__verb_s2360999472.elab  ; Verb body elaborated
  store i1 true, ptr @sparrow__http__routers__free_s3336129581.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__routers.elab  ; Routers body elaborated
  ret void
}


; String constants
@sparrow__http__routers.elab = linkonce_odr global i1 false
@sparrow__http__routers__handle_s4241686456.elab = linkonce_odr global i1 false
@sparrow__http__routers__object_routes.elab = linkonce_odr global i1 false
@sparrow__http__routers__add_s2938068683.elab = linkonce_odr global i1 false
@sparrow__http__routers__add_s2339947881.elab = linkonce_odr global i1 false
@sparrow__http__routers__set_fallback_s4262140548.elab = linkonce_odr global i1 false
@sparrow__http__routers__set_fallback_s3014145126.elab = linkonce_odr global i1 false
@sparrow__http__routers__find_s3136807877.elab = linkonce_odr global i1 false
@sparrow__http__routers__route_count_s3933725122.elab = linkonce_odr global i1 false
@sparrow__http__routers__has_streamed_body_s2305244708.elab = linkonce_odr global i1 false
@sparrow__http__routers__pattern_s3390576884.elab = linkonce_odr global i1 false
@sparrow__http__routers__verb_s2360999472.elab = linkonce_odr global i1 false
@sparrow__http__routers__free_s3336129581.elab = linkonce_odr global i1 false
@sparrow__http__routers__keep_s3752267852.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__routers__owned_route = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__routers__owned_route
@sparrow__http__routers__check_pattern_s2428157781.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [33 x i8] c"a route pattern starts with '/': ", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [46 x i8] c"a capture needs a name of 1 .. 32 characters: ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [40 x i8] c"a '*' capture must be the last segment: ", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [19 x i8] c"too many captures: ", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [28 x i8] c"a capture name is repeated: ", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [60 x i8] c": a streamed body is read on a worker, which may wait for it", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 60]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [16 x i8] c"the router holds", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [7 x i8] c" routes", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@sparrow__http__routers__capture_s3564347186.elab = linkonce_odr global i1 false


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
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 6}
!8 = !{i8 0, i8 2}
!9 = !{i8 0, i8 8}
!10 = !{i32 0, i32 -2147483648}
!11 = !{i32 1, i32 -2147483648}
!12 = !{i8 0, i8 3}
