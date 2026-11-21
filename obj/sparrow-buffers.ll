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
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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

  ; [sparrow-buffers.ads:21:4]
  ; CONST Max_Capacity : i32

; ============================================================
; FUNCTION Valid
  ; [sparrow-buffers.ads:31:4]
; ============================================================
define i8 @sparrow__buffers__valid_s2718500060(ptr nonnull readonly dereferenceable(21) %p0) inlinehint {
entry:
  %this_s11993 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.ads:32:7]
  ; RETURN from Valid
  ; [sparrow-buffers.ads:32:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s11993, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Data
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L4, label %L5  ; IF expression condition
L4:
  %t14 = getelementptr i8, ptr %this_s11993, i64 16  ; field
  %t15 = load i32, ptr %t14  ; .Length
  %t16 = add i32 0, 0
  %t17 = icmp eq i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  br label %L6
L6:
  br label %L3
L5:
  %t21 = getelementptr i8, ptr %this_s11993, i64 0  ; field
  %t22 = load {ptr, ptr}, ptr %t21  ; .Data
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %t24 = icmp eq ptr %a.data, null
  br i1 %t24, label %L7, label %L8, !prof !0
L7:
  br label %L9
L9:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; access-to-object attribute prefix is null
  unreachable
L8:
  %a.bounds = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t29 = add i32 0, 1
  %t30 = icmp eq i32 %a1.first, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_check12
Landthen_check12:
  br i1 %t32, label %Landthen_right10, label %Landthen_done11
Landthen_right10:
  %t35 = getelementptr i8, ptr %this_s11993, i64 0  ; field
  %t36 = load {ptr, ptr}, ptr %t35  ; .Data
  %a.data.37 = extractvalue {ptr, ptr} %t36, 0
  %t38 = icmp eq ptr %a.data.37, null
  br i1 %t38, label %L13, label %L14, !prof !0
L13:
  br label %L9  ; access-to-object attribute prefix is null
L14:
  %a.bounds.39 = extractvalue {ptr, ptr} %t36, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t43 = icmp sle i32 %a1.last, 1073741824
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_merge15
Landthen_merge15:
  br label %Landthen_done11
Landthen_done11:
  %t46 = phi i1 [ false, %Landthen_check12 ], [ %t45, %Landthen_merge15 ]
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_check18
Landthen_check18:
  br i1 %t48, label %Landthen_right16, label %Landthen_done17
Landthen_right16:
  %t50 = getelementptr i8, ptr %this_s11993, i64 16  ; field
  %t51 = load i32, ptr %t50  ; .Length
  %t54 = getelementptr i8, ptr %this_s11993, i64 0  ; field
  %t55 = load {ptr, ptr}, ptr %t54  ; .Data
  %a.data.56 = extractvalue {ptr, ptr} %t55, 0
  %t57 = icmp eq ptr %a.data.56, null
  br i1 %t57, label %L19, label %L20, !prof !0
L19:
  br label %L9  ; access-to-object attribute prefix is null
L20:
  %a.bounds.58 = extractvalue {ptr, ptr} %t55, 1
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = icmp sle i32 %t51, %a1.last.60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Landthen_merge21
Landthen_merge21:
  br label %Landthen_done17
Landthen_done17:
  %t64 = phi i1 [ false, %Landthen_check18 ], [ %t63, %Landthen_merge21 ]
  %t65 = zext i1 %t64 to i8
  br label %L22
L22:
  br label %L3
L3:
  %t66 = phi i8 [ %t18, %L6 ], [ %t65, %L22 ]
  ret i8 %t66
}


; ============================================================
; FUNCTION Capacity
  ; [sparrow-buffers.ads:35:4]
; ============================================================
define i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21) %p0) inlinehint {
entry:
  %this_s11995 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.ads:35:57]
  ; RETURN from Capacity
  ; [sparrow-buffers.ads:35:57]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s11995, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Data
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L26, label %L27  ; IF expression condition
L26:
  %t13 = add i32 0, 0
  br label %L28
L28:
  br label %L25
L27:
  %t16 = getelementptr i8, ptr %this_s11995, i64 0  ; field
  %t17 = load {ptr, ptr}, ptr %t16  ; .Data
  %a.data = extractvalue {ptr, ptr} %t17, 0
  %t19 = icmp eq ptr %a.data, null
  br i1 %t19, label %L29, label %L30, !prof !0
L29:
  br label %L31
L31:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access-to-object attribute prefix is null
  unreachable
L30:
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  br label %L32
L32:
  br label %L25
L25:
  %t24 = phi i32 [ %t13, %L28 ], [ %a1.last, %L32 ]
  ret i32 %t24
}


; ============================================================
; FUNCTION Content
  ; [sparrow-buffers.ads:37:4]
; ============================================================
define {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s11997 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.ads:37:52]
  ; RETURN from Content
  ; [sparrow-buffers.ads:37:52]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s11997, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Data
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L36, label %L37  ; IF expression condition
L36:
  %t13 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L38
L38:
  br label %L35
L37:
  %t17 = getelementptr i8, ptr %this_s11997, i64 0  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Data
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L39, label %L40, !prof !0
L39:
  br label %L41
L41:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; access check (null dereference)
  unreachable
L40:
  %t27 = add i32 0, 1
  %t29 = getelementptr i8, ptr %this_s11997, i64 16  ; field
  %t30 = load i32, ptr %t29  ; .Length
  %t31 = icmp slt i32 %t27, %a1.first
  %t32 = icmp sgt i32 %t27, %a1.last
  %t33 = or i1 %t31, %t32
  %t34 = icmp slt i32 %t30, %a1.first
  %t35 = or i1 %t33, %t34
  %t36 = icmp sgt i32 %t30, %a1.last
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 %t27, %t30
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L42, label %L43, !prof !0
L42:
  br label %L41  ; slice bound outside array
L43:
  %t40 = sub i32 %t27, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t40  ; &A (slice'FIRST)
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t27, ptr %a1.first.addr.43
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t30, ptr %a1.last.addr.44
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr %a.bounds.slot, 1
  br label %L44
L44:
  br label %L35
L35:
  %t47 = phi {ptr, ptr} [ %fat, %L38 ], [ %fat.46, %L44 ]
  %a.data.48 = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 1
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.62 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.63 = getelementptr i8, ptr %a.bounds.62, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.62, ptr %a.bounds.49, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data.48, i64 %t60, i1 false)
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.62, 1
  ret {ptr, ptr} %fat.65
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-buffers.adb:13:4]
; ============================================================
define void @sparrow__buffers__free_s2370060905(ptr nonnull noalias %p0) {
entry:
  %text_s12017 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.adb:14:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load {ptr, ptr}, ptr %text_s12017
  %t6 = inttoptr i64 0 to ptr
  %t8 = extractvalue {ptr, ptr} %t5, 0
  %t7 = icmp ne ptr %t8, %t6
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L48, label %L49  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L48:
  ; [sparrow-buffers.adb:15:10]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %text_s12017
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t14 = icmp eq ptr %a.data, null
  br i1 %t14, label %L50, label %L51
L51:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = icmp slt i64 %t25, 0
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = add i64 %t27, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__buffers__ptr_str, ptr %a.bounds, i64 %t28)
  br label %L50
L50:
  store {ptr, ptr} zeroinitializer, ptr %text_s12017
  br label %L47
L49:
  br label %L47
  ; -- END IF
L47:
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-buffers.adb:25:4]
; ============================================================
define void @sparrow__buffers__free_s3262354864(ptr nonnull noalias %p0) {
entry:
  %index_s12023 = alloca i32  ; loop parameter
  %t47 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L53, label %L52, !prof !1  ; stack extent probe
L52:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L53
L53:
  %list_s12022 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.adb:26:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load {ptr, ptr}, ptr %list_s12022
  %t6 = inttoptr i64 0 to ptr
  %t8 = extractvalue {ptr, ptr} %t5, 0
  %t7 = icmp ne ptr %t8, %t6
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L55, label %L56  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L55:
  ; [sparrow-buffers.adb:27:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t11 = load {ptr, ptr}, ptr %list_s12022
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %t13 = icmp eq ptr %a.data, null
  br i1 %t13, label %L57, label %L58, !prof !0
L57:
  br label %L59
L59:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; access-to-object attribute prefix is null
  unreachable
L58:
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L63, label %L60, !prof !5  ; -> loop.exit / loop.init
L60:
  store i32 %a1.first, ptr %index_s12023
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L61
L61:
  %t22 = load i32, ptr %index_s12023
  ; [sparrow-buffers.adb:28:13]
  ; CALL Free
  ; apply Free (procedure)
  %t23 = load {ptr, ptr}, ptr %list_s12022
  %a.data.25 = extractvalue {ptr, ptr} %t23, 0
  %t26 = icmp eq ptr %a.data.25, null
  br i1 %t26, label %L64, label %L65, !prof !0
L64:
  br label %L59  ; access check (null dereference)
L65:
  %a.data.27 = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = load i32, ptr %index_s12023, !range !7
  %a.last = sext i32 %t33 to i64
  %t35 = sext i32 %a1.first.30 to i64
  %t36 = sext i32 %a1.last.32 to i64
  %index.offset = sub i64 %a.last, %t35  ; index - first
  %t38 = sub i64 %t36, %t35
  %t39 = add i64 %t38, 1
  %t40 = icmp slt i64 %t39, 1
  %index.room = select i1 %t40, i64 0, i64 %t39  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L66, label %L67, !prof !0
L66:
  br label %L59  ; index check failed
L67:
  %t43 = sext i32 %t33 to i64
  %t44 = sext i32 %a1.first.30 to i64
  %elt.offset = sub nsw i64 %t43, %t44  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds {ptr, ptr}, ptr %a.data.27, i64 %elt.offset  ; &A (I)
  %t48 = load {ptr, ptr}, ptr %a.elt.addr
  store {ptr, ptr} %t48, ptr %t47  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t47)
  %t49 = load {ptr, ptr}, ptr %t47  ; copy-out
  store {ptr, ptr} %t49, ptr %a.elt.addr  ; OUT param copy-back
  br label %L62
L62:
  %Index.at.last = icmp eq i32 %t22, %a1.last
  br i1 %Index.at.last, label %L63, label %L68  ; -> loop.exit / loop.inc
L68:
  %t51 = add nsw i32 %t22, 1
  store i32 %t51, ptr %index_s12023
  br label %L61
L63:
  ; [sparrow-buffers.adb:30:10]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %list_s12022
  %a.data.54 = extractvalue {ptr, ptr} %fat, 0
  %t55 = icmp eq ptr %a.data.54, null
  br i1 %t55, label %L69, label %L70
L70:
  %a.bounds.56 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = sext i32 %a1.first.58 to i64
  %t62 = sext i32 %a1.last.60 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = icmp slt i64 %t66, 0
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = mul i64 %t68, 16  ; * element size
  %t70 = add i64 %t69, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__buffers__string_list_access, ptr %a.bounds.56, i64 %t70)
  br label %L69
L69:
  store {ptr, ptr} zeroinitializer, ptr %list_s12022
  br label %L54
L56:
  br label %L54
  ; -- END IF
L54:
  ret void
}


; ============================================================
; PROCEDURE Allocate
  ; [sparrow-buffers.adb:38:4]
; ============================================================
define void @sparrow__buffers__allocate_s2906297748(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1) {
entry:
  %capacity_s12025 = alloca i32
  %t13 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t42 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  %into_s12024 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %capacity_s12025
  ; [sparrow-buffers.adb:39:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t6 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %into_s12024)
  %t7 = load i32, ptr %capacity_s12025, !range !7
  %t8 = icmp slt i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L74, label %L75  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L74:
  ; [sparrow-buffers.adb:40:10]
  ; CALL Free
  ; apply Free (procedure)
  %t12 = getelementptr i8, ptr %into_s12024, i64 0  ; field
  %t14 = load {ptr, ptr}, ptr %t12
  store {ptr, ptr} %t14, ptr %t13  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t13)
  %t15 = load {ptr, ptr}, ptr %t13  ; copy-out
  store {ptr, ptr} %t15, ptr %t12  ; OUT param copy-back
  ; [sparrow-buffers.adb:41:10]
  ; ASSIGN .Data :=
  %t17 = getelementptr i8, ptr %into_s12024, i64 0  ; field
  %t19 = load i32, ptr %capacity_s12025, !range !7
  %t20 = sext i32 1 to i64
  %t21 = sext i32 %t19 to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = mul i64 %t25, 1
  %t27 = icmp slt i64 %t26, 0
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = icmp ugt i64 %t28, 2147483647
  br i1 %t29, label %L76, label %L77, !prof !0
L76:
  br label %L78
L78:
  %t30 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t30)  ; aggregate size exceeds INTEGER range
  unreachable
L77:
  %t31 = add i64 %t28, 8  ; the bounds lead the elements
  %t32 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t31)  ; collection pool
  %t33 = getelementptr i8, ptr %t32, i64 8  ; past the bounds
  %t35 = icmp sgt i32 1, %t19
  br i1 %t35, label %L79, label %L80
L80:
  %t36 = icmp slt i32 1, 1
  br i1 %t36, label %L83, label %L81, !prof !0
L81:
  %t37 = icmp sgt i32 1, 2147483647
  br i1 %t37, label %L83, label %L82, !prof !0
L83:
  br label %L84
L84:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; aggregate index subtype check
  unreachable
L82:
  %t39 = icmp slt i32 %t19, 1
  br i1 %t39, label %L87, label %L85, !prof !0
L85:
  %t40 = icmp sgt i32 %t19, 2147483647
  br i1 %t40, label %L87, label %L86, !prof !0
L87:
  br label %L84  ; aggregate index subtype check
L86:
  br label %L79
L79:
  %t43 = icmp sgt i32 1, %t19
  br i1 %t43, label %L91, label %L88, !prof !5  ; -> loop.exit / loop.init
L88:
  store i32 1, ptr %t42
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L89
L89:
  %t45 = load i32, ptr %t42
  %t46 = sub i32 %t45, 1
  %t47 = add i8 0, 32
  %t50 = zext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 255
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L93, label %L92, !prof !1
L92:
  br label %L84  ; bound check
L93:
  %t54 = getelementptr i8, ptr %t33, i32 %t46
  store i8 %t47, ptr %t54
  br label %L90
L90:
  %t55 = icmp eq i32 %t45, %t19
  br i1 %t55, label %L91, label %L94  ; -> loop.exit / loop.inc
L94:
  %t56 = add nsw i32 %t45, 1
  store i32 %t56, ptr %t42
  br label %L89
L91:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t19, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.65
  %t67 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t67, label %L95, label %L96
L96:
  %t70 = icmp sge i32 %a1.first, 1
  %t71 = icmp sle i32 %a1.first, 2147483647
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L98, label %L97, !prof !1
L97:
  br label %L84  ; bound check
L98:
  %t75 = icmp sge i32 %a1.last, 1
  %t76 = icmp sle i32 %a1.last, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L100, label %L99, !prof !1
L99:
  br label %L84  ; bound check
L100:
  br label %L95
L95:
  %t78 = sext i32 %a1.first to i64
  %t79 = sext i32 %a1.last to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = getelementptr i8, ptr %t32, i64 8  ; past the bounds
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %t32, i32 0
  store i32 %a1.first, ptr %a1.first.addr.85
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %t32, i32 1
  store i32 %a1.last, ptr %a1.last.addr.86
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %t32, 1
  store {ptr, ptr} %fat.88, ptr %t17  ; assignment
  br label %L73
L75:
  br label %L73
  ; -- END IF
L73:
  ; [sparrow-buffers.adb:44:7]
  ; ASSIGN .Length :=
  %t90 = getelementptr i8, ptr %into_s12024, i64 16  ; field
  %t91 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t91, ptr %t90  ; assignment
  ; [sparrow-buffers.adb:45:7]
  ; ASSIGN .Overflowed :=
  %t93 = getelementptr i8, ptr %into_s12024, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t93  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-buffers.adb:52:4]
; ============================================================
define void @sparrow__buffers__free_s2642611327(ptr nonnull noalias dereferenceable(21) %p0) {
entry:
  %t7 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L102, label %L101, !prof !1  ; stack extent probe
L101:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L102
L102:
  %this_s12026 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.adb:53:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %this_s12026, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t6
  store {ptr, ptr} %t8, ptr %t7  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t7)
  %t9 = load {ptr, ptr}, ptr %t7  ; copy-out
  store {ptr, ptr} %t9, ptr %t6  ; OUT param copy-back
  ; [sparrow-buffers.adb:54:7]
  ; ASSIGN .Length :=
  %t11 = getelementptr i8, ptr %this_s12026, i64 16  ; field
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t12, ptr %t11  ; assignment
  ; [sparrow-buffers.adb:55:7]
  ; ASSIGN .Overflowed :=
  %t14 = getelementptr i8, ptr %this_s12026, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t14  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Clear
  ; [sparrow-buffers.adb:62:4]
; ============================================================
define void @sparrow__buffers__clear_s2642611327(ptr nonnull noalias nocapture dereferenceable(21) %p0) nounwind uwtable {
entry:
  %this_s12027 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-buffers.adb:63:7]
  ; ASSIGN .Length :=
  %t6 = getelementptr i8, ptr %this_s12027, i64 16  ; field
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %t6  ; assignment
  ; [sparrow-buffers.adb:64:7]
  ; ASSIGN .Overflowed :=
  %t9 = getelementptr i8, ptr %this_s12027, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t9  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Grow
  ; [sparrow-buffers.adb:72:4]
; ============================================================
define void @sparrow__buffers__grow_s2906297748(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1) {
entry:
  %needed_s12030 = alloca i32
  %new_capacity_s12031 = alloca i32
  %larger_s12032 = alloca {ptr, ptr}
  %t69 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L106, label %L105, !prof !1  ; stack extent probe
L105:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L106
L106:
  %this_s12029 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %needed_s12030
  ; [sparrow-buffers.adb:74:7]
  ; VAR New_Capacity : i32
  ; apply Capacity (function)
  %t7 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %this_s12029)
  %t8 = add i32 0, 256
  %t9 = icmp sgt i32 %t7, %t8
  %t5 = select i1 %t9, i32 %t7, i32 %t8  ; 'MAX
  %t12 = icmp sge i32 %t5, 1
  %t13 = icmp sle i32 %t5, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L108, label %L107, !prof !1
L107:
  br label %L109
L109:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L108:
  store i32 %t5, ptr %new_capacity_s12031
  ; [sparrow-buffers.adb:75:7]
  ; VAR Larger : {ptr, ptr}
  store {ptr, ptr} zeroinitializer, ptr %larger_s12032  ; default null
  ; [sparrow-buffers.adb:77:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L110
  ; -- loop header (L110)
L110:
  ; -- WHILE condition
  %t17 = load i32, ptr %new_capacity_s12031, !range !7
  %t18 = load i32, ptr %needed_s12030, !range !7
  %t19 = icmp slt i32 %t17, %t18
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L111, label %L112  ; WHILE cond -> body/exit
  ; -- loop body (L111)
L111:
  ; [sparrow-buffers.adb:78:10]
  ; ASSIGN New_Capacity :=
  ; [sparrow-buffers.adb:78:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t22 = load i32, ptr %new_capacity_s12031, !range !7
  %t23 = add i32 0, 536870912
  %t24 = icmp sgt i32 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L114, label %L115  ; IF expression condition
L114:
  br label %L116
L116:
  br label %L113
L115:
  %t28 = load i32, ptr %new_capacity_s12031, !range !7
  %t29 = add i32 0, 2
  %t31 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L117, label %L118, !prof !0
L117:
  br label %L109  ; arithmetic overflow
L118:
  br label %L119
L119:
  br label %L113
L113:
  %t34 = phi i32 [ 1073741824, %L116 ], [ %t32, %L119 ]
  store i32 %t34, ptr %new_capacity_s12031  ; assignment
  ; -- back to loop header
  br label %L110
  ; -- END LOOP (L112)
L112:
  ; [sparrow-buffers.adb:81:7]
  ; ASSIGN New_Capacity :=
  %t37 = load i32, ptr %new_capacity_s12031, !range !7
  %t39 = icmp slt i32 %t37, 1073741824
  %t36 = select i1 %t39, i32 %t37, i32 1073741824  ; 'MIN
  %t43 = icmp sge i32 %t36, 1
  %t44 = icmp sle i32 %t36, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L121, label %L120, !prof !1
L120:
  br label %L109  ; bound check
L121:
  store i32 %t36, ptr %new_capacity_s12031  ; assignment
  ; [sparrow-buffers.adb:82:7]
  ; ASSIGN Larger :=
  %t47 = load i32, ptr %new_capacity_s12031, !range !7
  %t48 = sext i32 1 to i64
  %t49 = sext i32 %t47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = mul i64 %t53, 1
  %t55 = icmp slt i64 %t54, 0
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = icmp ugt i64 %t56, 2147483647
  br i1 %t57, label %L122, label %L123, !prof !0
L122:
  br label %L124
L124:
  %t58 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t58)  ; aggregate size exceeds INTEGER range
  unreachable
L123:
  %t59 = add i64 %t56, 8  ; the bounds lead the elements
  %t60 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t59)  ; collection pool
  %t61 = getelementptr i8, ptr %t60, i64 8  ; past the bounds
  %t63 = icmp sgt i32 1, %t47
  br i1 %t63, label %L125, label %L126
L126:
  %t64 = icmp slt i32 1, 1
  br i1 %t64, label %L129, label %L127, !prof !0
L127:
  %t65 = icmp sgt i32 1, 2147483647
  br i1 %t65, label %L129, label %L128, !prof !0
L129:
  br label %L109  ; aggregate index subtype check
L128:
  %t66 = icmp slt i32 %t47, 1
  br i1 %t66, label %L132, label %L130, !prof !0
L130:
  %t67 = icmp sgt i32 %t47, 2147483647
  br i1 %t67, label %L132, label %L131, !prof !0
L132:
  br label %L109  ; aggregate index subtype check
L131:
  br label %L125
L125:
  %t70 = icmp sgt i32 1, %t47
  br i1 %t70, label %L136, label %L133, !prof !5  ; -> loop.exit / loop.init
L133:
  store i32 1, ptr %t69
  %iteration.mark.71 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L134
L134:
  %t72 = load i32, ptr %t69
  %t73 = sub i32 %t72, 1
  %t74 = add i8 0, 32
  %t77 = zext i8 %t74 to i32
  %t78 = icmp sge i32 %t77, 0
  %t79 = icmp sle i32 %t77, 255
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L138, label %L137, !prof !1
L137:
  br label %L109  ; bound check
L138:
  %t81 = getelementptr i8, ptr %t61, i32 %t73
  store i8 %t74, ptr %t81
  br label %L135
L135:
  %t82 = icmp eq i32 %t72, %t47
  br i1 %t82, label %L136, label %L139  ; -> loop.exit / loop.inc
L139:
  %t83 = add nsw i32 %t72, 1
  store i32 %t83, ptr %t69
  br label %L134
L136:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t47, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.92
  %t94 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t94, label %L140, label %L141
L141:
  %t97 = icmp sge i32 %a1.first, 1
  %t98 = icmp sle i32 %a1.first, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L143, label %L142, !prof !1
L142:
  br label %L109  ; bound check
L143:
  %t102 = icmp sge i32 %a1.last, 1
  %t103 = icmp sle i32 %a1.last, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L145, label %L144, !prof !1
L144:
  br label %L109  ; bound check
L145:
  br label %L140
L140:
  %t105 = sext i32 %a1.first to i64
  %t106 = sext i32 %a1.last to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = getelementptr i8, ptr %t60, i64 8  ; past the bounds
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %t60, i32 0
  store i32 %a1.first, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %t60, i32 1
  store i32 %a1.last, ptr %a1.last.addr.113
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %t60, 1
  store {ptr, ptr} %fat.115, ptr %larger_s12032  ; assignment
  ; [sparrow-buffers.adb:83:7]
  ; IF statement
  ; -- evaluate condition
  %t118 = getelementptr i8, ptr %this_s12029, i64 0  ; field
  %t119 = load {ptr, ptr}, ptr %t118  ; .Data
  %t120 = inttoptr i64 0 to ptr
  %t122 = extractvalue {ptr, ptr} %t119, 0
  %t121 = icmp ne ptr %t122, %t120
  %t123 = zext i1 %t121 to i8
  %t124 = icmp ne i8 %t123, 0
  br i1 %t124, label %L147, label %L148  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L147:
  ; [sparrow-buffers.adb:84:10]
  ; ASSIGN indexed/slice :=
  %t125 = load {ptr, ptr}, ptr %larger_s12032
  %a.data = extractvalue {ptr, ptr} %t125, 0
  %a.bounds.127 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %t132 = icmp eq ptr %a.data, null
  br i1 %t132, label %L149, label %L150, !prof !0
L149:
  br label %L109  ; access check (null dereference)
L150:
  %t133 = add i32 0, 1
  %t135 = getelementptr i8, ptr %this_s12029, i64 16  ; field
  %t136 = load i32, ptr %t135  ; .Length
  %t137 = sext i32 %t133 to i64
  %t138 = sext i32 %t136 to i64
  %t139 = sext i32 %a1.first.129 to i64
  %t140 = sext i32 %a1.last.131 to i64
  %t141 = icmp slt i64 %t137, %t139
  %t142 = icmp sgt i64 %t137, %t140
  %t143 = or i1 %t141, %t142
  %t144 = icmp slt i64 %t138, %t139
  %t145 = or i1 %t143, %t144
  %t146 = icmp sgt i64 %t138, %t140
  %t147 = or i1 %t145, %t146
  %t148 = icmp sle i64 %t137, %t138
  %t149 = and i1 %t147, %t148
  br i1 %t149, label %L151, label %L152, !prof !0
L151:
  br label %L109  ; slice bound outside array
L152:
  %t150 = sub i64 %t137, %t139  ; slice start - array low
  %t151 = sext i64 %t137 to i128
  %t152 = sext i64 %t138 to i128
  %t153 = sub i128 %t152, %t151
  %t154 = add i128 %t153, 1
  %t155 = icmp sgt i128 %t151, %t152
  %t156 = select i1 %t155, i128 0, i128 %t154
  %t157 = trunc i128 %t156 to i64
  %t159 = getelementptr i8, ptr %this_s12029, i64 0  ; field
  %t160 = load {ptr, ptr}, ptr %t159  ; .Data
  %a.data.161 = extractvalue {ptr, ptr} %t160, 0
  %a.bounds.162 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %t167 = icmp eq ptr %a.data.161, null
  br i1 %t167, label %L153, label %L154, !prof !0
L153:
  br label %L109  ; access check (null dereference)
L154:
  %t168 = add i32 0, 1
  %t170 = getelementptr i8, ptr %this_s12029, i64 16  ; field
  %t171 = load i32, ptr %t170  ; .Length
  %t172 = sext i32 %t168 to i64
  %t173 = sext i32 %t171 to i64
  %t174 = sext i32 %a1.first.164 to i64
  %t175 = sext i32 %a1.last.166 to i64
  %t176 = icmp slt i64 %t172, %t174
  %t177 = icmp sgt i64 %t172, %t175
  %t178 = or i1 %t176, %t177
  %t179 = icmp slt i64 %t173, %t174
  %t180 = or i1 %t178, %t179
  %t181 = icmp sgt i64 %t173, %t175
  %t182 = or i1 %t180, %t181
  %t183 = icmp sle i64 %t172, %t173
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L155, label %L156, !prof !0
L155:
  br label %L109  ; slice bound outside array
L156:
  %t185 = sub i64 %t172, %t174  ; slice start - array low
  %t186 = sext i64 %t172 to i128
  %t187 = sext i64 %t173 to i128
  %t188 = sub i128 %t187, %t186
  %t189 = add i128 %t188, 1
  %t190 = icmp sgt i128 %t186, %t187
  %t191 = select i1 %t190, i128 0, i128 %t189
  %t192 = trunc i128 %t191 to i64
  %t193 = icmp ne i64 %t192, %t157
  br i1 %t193, label %L157, label %L158, !prof !0
L157:
  br label %L109  ; length check failed
L158:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t150  ; &A (component)
  %a.elt.addr.195 = getelementptr inbounds [1 x i8], ptr %a.data.161, i64 %t185  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.195, i64 %t157, i1 false)
  ; [sparrow-buffers.adb:85:10]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  %t197 = getelementptr i8, ptr %this_s12029, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.198 = load {ptr, ptr}, ptr %t197
  %a.data.199 = extractvalue {ptr, ptr} %fat.198, 0
  %t200 = icmp eq ptr %a.data.199, null
  br i1 %t200, label %L159, label %L160
L160:
  %a.bounds.201 = extractvalue {ptr, ptr} %fat.198, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = sext i32 %a1.first.203 to i64
  %t207 = sext i32 %a1.last.205 to i64
  %t208 = sub i64 %t207, %t206
  %t209 = add i64 %t208, 1
  %t210 = icmp sgt i64 %t206, %t207
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t212 = icmp slt i64 %t211, 0
  %t213 = select i1 %t212, i64 0, i64 %t211
  %t214 = add i64 %t213, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__buffers__ptr_str, ptr %a.bounds.201, i64 %t214)
  br label %L159
L159:
  store {ptr, ptr} zeroinitializer, ptr %t197
  br label %L146
L148:
  br label %L146
  ; -- END IF
L146:
  ; [sparrow-buffers.adb:88:7]
  ; ASSIGN .Data :=
  %t216 = getelementptr i8, ptr %this_s12029, i64 0  ; field
  %t217 = load {ptr, ptr}, ptr %larger_s12032
  store {ptr, ptr} %t217, ptr %t216  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Reserve
  ; [sparrow-buffers.adb:95:4]
; ============================================================
define void @sparrow__buffers__reserve_s2906297748(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1) {
entry:
  %extra_s12034 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L162, label %L161, !prof !1  ; stack extent probe
L161:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L162
L162:
  %this_s12033 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %extra_s12034
  ; [sparrow-buffers.adb:96:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %extra_s12034, !range !8
  %t8 = getelementptr i8, ptr %this_s12033, i64 16  ; field
  %t9 = load i32, ptr %t8  ; .Length
  %t11 = sub nsw i32 1073741824, %t9  ; wrapping here is erroneous or impossible
  %t12 = icmp sle i32 %t5, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_check166
Landthen_check166:
  br i1 %t14, label %Landthen_right164, label %Landthen_done165
Landthen_right164:
  %t16 = getelementptr i8, ptr %this_s12033, i64 16  ; field
  %t17 = load i32, ptr %t16  ; .Length
  %t18 = load i32, ptr %extra_s12034, !range !8
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t17, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L167, label %L168, !prof !0
L167:
  br label %L169
L169:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; arithmetic overflow
  unreachable
L168:
  ; apply Capacity (function)
  %t25 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %this_s12033)
  %t26 = icmp sgt i32 %t21, %t25
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Landthen_merge170
Landthen_merge170:
  br label %Landthen_done165
Landthen_done165:
  %t29 = phi i1 [ false, %Landthen_check166 ], [ %t28, %Landthen_merge170 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-buffers.adb:97:10]
  ; CALL Grow
  ; apply Grow (procedure)
  %t34 = getelementptr i8, ptr %this_s12033, i64 16  ; field
  %t35 = load i32, ptr %t34  ; .Length
  %t36 = load i32, ptr %extra_s12034, !range !8
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L173, label %L174, !prof !0
L173:
  br label %L169  ; arithmetic overflow
L174:
  %t43 = icmp sge i32 %t39, 1
  %t44 = icmp sle i32 %t39, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L176, label %L175, !prof !1
L175:
  br label %L169  ; bound check
L176:
  call void @sparrow__buffers__grow_s2906297748(ptr %this_s12033, i32 %t39)
  br label %L163
L172:
  br label %L163
  ; -- END IF
L163:
  ret void
}


; ============================================================
; PROCEDURE Extend
  ; [sparrow-buffers.adb:105:4]
; ============================================================
define void @sparrow__buffers__extend_s2906297748(ptr nonnull noalias nocapture dereferenceable(21) %p0, i32 %p1) {
entry:
  %count_s12036 = alloca i32
  %this_s12035 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %count_s12036
  ; [sparrow-buffers.adb:106:7]
  ; ASSIGN .Length :=
  %t6 = getelementptr i8, ptr %this_s12035, i64 16  ; field
  %t8 = getelementptr i8, ptr %this_s12035, i64 16  ; field
  %t9 = load i32, ptr %t8  ; .Length
  %t10 = load i32, ptr %count_s12036, !range !8
  %t12 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t9, i32 %t10)
  %t13 = extractvalue {i32, i1} %t12, 0
  %t14 = extractvalue {i32, i1} %t12, 1
  br i1 %t14, label %L179, label %L180, !prof !0
L179:
  br label %L181
L181:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; arithmetic overflow
  unreachable
L180:
  %t18 = icmp sge i32 %t13, 0
  %t19 = icmp sle i32 %t13, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L183, label %L182, !prof !1
L182:
  br label %L181  ; bound check
L183:
  store i32 %t13, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Truncate
  ; [sparrow-buffers.adb:113:4]
; ============================================================
define void @sparrow__buffers__truncate_s2906297748(ptr nonnull noalias nocapture dereferenceable(21) %p0, i32 %p1) nounwind uwtable {
entry:
  %length_s12038 = alloca i32
  %this_s12037 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %length_s12038
  ; [sparrow-buffers.adb:114:7]
  ; ASSIGN .Length :=
  %t6 = getelementptr i8, ptr %this_s12037, i64 16  ; field
  %t7 = load i32, ptr %length_s12038, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Consume
  ; [sparrow-buffers.adb:121:4]
; ============================================================
define void @sparrow__buffers__consume_s2906297748(ptr nonnull noalias nocapture dereferenceable(21) %p0, i32 %p1) {
entry:
  %count_s12040 = alloca i32
  %remaining_s12041 = alloca i32
  %this_s12039 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %count_s12040
  ; [sparrow-buffers.adb:122:7]
  ; CONST Remaining : i32
  %t6 = getelementptr i8, ptr %this_s12039, i64 16  ; field
  %t7 = load i32, ptr %t6  ; .Length
  %t8 = load i32, ptr %count_s12040, !range !8
  %t10 = sub nsw i32 %t7, %t8  ; wrapping here is erroneous or impossible
  store i32 %t10, ptr %remaining_s12041
  ; [sparrow-buffers.adb:124:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i32, ptr %remaining_s12041, !range !8
  %t12 = add i32 0, 0
  %t13 = icmp sgt i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L189, label %L190  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L189:
  ; [sparrow-buffers.adb:125:10]
  ; ASSIGN indexed/slice :=
  %t17 = getelementptr i8, ptr %this_s12039, i64 0  ; field
  %t18 = load {ptr, ptr}, ptr %t17  ; .Data
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp eq ptr %a.data, null
  br i1 %t25, label %L191, label %L192, !prof !0
L191:
  br label %L193
L193:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; access check (null dereference)
  unreachable
L192:
  %t27 = add i32 0, 1
  %t28 = load i32, ptr %remaining_s12041, !range !8
  %t29 = sext i32 %t27 to i64
  %t30 = sext i32 %t28 to i64
  %t31 = sext i32 %a1.first to i64
  %t32 = sext i32 %a1.last to i64
  %t33 = icmp slt i64 %t29, %t31
  %t34 = icmp sgt i64 %t29, %t32
  %t35 = or i1 %t33, %t34
  %t36 = icmp slt i64 %t30, %t31
  %t37 = or i1 %t35, %t36
  %t38 = icmp sgt i64 %t30, %t32
  %t39 = or i1 %t37, %t38
  %t40 = icmp sle i64 %t29, %t30
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L194, label %L195, !prof !0
L194:
  br label %L193  ; slice bound outside array
L195:
  %t42 = sub i64 %t29, %t31  ; slice start - array low
  %t43 = sext i64 %t29 to i128
  %t44 = sext i64 %t30 to i128
  %t45 = sub i128 %t44, %t43
  %t46 = add i128 %t45, 1
  %t47 = icmp sgt i128 %t43, %t44
  %t48 = select i1 %t47, i128 0, i128 %t46
  %t49 = trunc i128 %t48 to i64
  %t51 = getelementptr i8, ptr %this_s12039, i64 0  ; field
  %t52 = load {ptr, ptr}, ptr %t51  ; .Data
  %a.data.53 = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = icmp eq ptr %a.data.53, null
  br i1 %t59, label %L196, label %L197, !prof !0
L196:
  br label %L193  ; access check (null dereference)
L197:
  %t60 = load i32, ptr %count_s12040, !range !8
  %t61 = add i32 0, 1
  %t63 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t60, i32 %t61)
  %t64 = extractvalue {i32, i1} %t63, 0
  %t65 = extractvalue {i32, i1} %t63, 1
  br i1 %t65, label %L198, label %L199, !prof !0
L198:
  br label %L193  ; arithmetic overflow
L199:
  %t67 = getelementptr i8, ptr %this_s12039, i64 16  ; field
  %t68 = load i32, ptr %t67  ; .Length
  %t69 = sext i32 %t64 to i64
  %t70 = sext i32 %t68 to i64
  %t71 = sext i32 %a1.first.56 to i64
  %t72 = sext i32 %a1.last.58 to i64
  %t73 = icmp slt i64 %t69, %t71
  %t74 = icmp sgt i64 %t69, %t72
  %t75 = or i1 %t73, %t74
  %t76 = icmp slt i64 %t70, %t71
  %t77 = or i1 %t75, %t76
  %t78 = icmp sgt i64 %t70, %t72
  %t79 = or i1 %t77, %t78
  %t80 = icmp sle i64 %t69, %t70
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L200, label %L201, !prof !0
L200:
  br label %L193  ; slice bound outside array
L201:
  %t82 = sub i64 %t69, %t71  ; slice start - array low
  %t83 = sext i64 %t69 to i128
  %t84 = sext i64 %t70 to i128
  %t85 = sub i128 %t84, %t83
  %t86 = add i128 %t85, 1
  %t87 = icmp sgt i128 %t83, %t84
  %t88 = select i1 %t87, i128 0, i128 %t86
  %t89 = trunc i128 %t88 to i64
  %t90 = icmp ne i64 %t89, %t49
  br i1 %t90, label %L202, label %L203, !prof !0
L202:
  br label %L193  ; length check failed
L203:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t42  ; &A (component)
  %a.elt.addr.92 = getelementptr inbounds [1 x i8], ptr %a.data.53, i64 %t82  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.92, i64 %t49, i1 false)
  br label %L188
L190:
  br label %L188
  ; -- END IF
L188:
  ; [sparrow-buffers.adb:127:7]
  ; ASSIGN .Length :=
  %t94 = getelementptr i8, ptr %this_s12039, i64 16  ; field
  %t95 = load i32, ptr %remaining_s12041, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t95, ptr %t94  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-buffers.adb:134:4]
; ============================================================
define void @sparrow__buffers__append_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %text_s12043 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L205, label %L204, !prof !1  ; stack extent probe
L204:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L205
L205:
  %to_s12042 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12043
  ; [sparrow-buffers.adb:135:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t7 = load {ptr, ptr}, ptr %text_s12043
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = sext i32 %a1.first to i64
  %t14 = sext i32 %a1.last to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %t21 = sext i32 0 to i64
  %t22 = sext i32 2147483647 to i64
  %t23 = icmp sge i64 %t18, %t21
  %t24 = icmp sle i64 %t18, %t22
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L207, label %L206, !prof !1
L206:
  br label %L208
L208:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L207:
  %t27 = trunc i64 %t18 to i32
  call void @sparrow__buffers__reserve_s2906297748(ptr %to_s12042, i32 %t27)
  ; [sparrow-buffers.adb:136:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load {ptr, ptr}, ptr %text_s12043
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  ; apply Capacity (function)
  %t42 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %to_s12042)
  %t44 = getelementptr i8, ptr %to_s12042, i64 16  ; field
  %t45 = load i32, ptr %t44  ; .Length
  %t47 = sub nsw i32 %t42, %t45  ; wrapping here is erroneous or impossible
  %t49 = sext i32 %t47 to i64
  %t48 = icmp sgt i64 %t40, %t49
  %t50 = zext i1 %t48 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L210, label %L211  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L210:
  ; [sparrow-buffers.adb:137:10]
  ; ASSIGN .Overflowed :=
  %t53 = getelementptr i8, ptr %to_s12042, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t53  ; assignment
  ; [sparrow-buffers.adb:138:10]
  ; RETURN from Append
  ret void
L211:
  br label %L209
  ; -- END IF
L209:
  ; [sparrow-buffers.adb:141:7]
  ; IF statement
  ; -- evaluate condition
  %t56 = load {ptr, ptr}, ptr %text_s12043
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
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
  %t68 = add i32 0, 0
  %t70 = sext i32 %t68 to i64
  %t69 = icmp sgt i64 %t67, %t70
  %t71 = zext i1 %t69 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L213, label %L214  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L213:
  ; [sparrow-buffers.adb:142:10]
  ; ASSIGN indexed/slice :=
  %t74 = getelementptr i8, ptr %to_s12042, i64 0  ; field
  %t75 = load {ptr, ptr}, ptr %t74  ; .Data
  %a.data = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp eq ptr %a.data, null
  br i1 %t82, label %L215, label %L216, !prof !0
L215:
  br label %L208  ; access check (null dereference)
L216:
  %t84 = getelementptr i8, ptr %to_s12042, i64 16  ; field
  %t85 = load i32, ptr %t84  ; .Length
  %t86 = add i32 0, 1
  %t88 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t85, i32 %t86)
  %t89 = extractvalue {i32, i1} %t88, 0
  %t90 = extractvalue {i32, i1} %t88, 1
  br i1 %t90, label %L217, label %L218, !prof !0
L217:
  br label %L208  ; arithmetic overflow
L218:
  %t92 = getelementptr i8, ptr %to_s12042, i64 16  ; field
  %t93 = load i32, ptr %t92  ; .Length
  %t95 = load {ptr, ptr}, ptr %text_s12043
  %a.bounds.96 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = sext i32 %a1.first.98 to i64
  %t102 = sext i32 %a1.last.100 to i64
  %t103 = sub i64 %t102, %t101
  %t104 = add i64 %t103, 1
  %t105 = icmp sgt i64 %t101, %t102
  %t106 = select i1 %t105, i64 0, i64 %t104
  %t108 = sext i32 %t93 to i64
  %t109 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t108, i64 %t106)
  %t110 = extractvalue {i64, i1} %t109, 0
  %t111 = extractvalue {i64, i1} %t109, 1
  br i1 %t111, label %L219, label %L220, !prof !0
L219:
  br label %L208  ; arithmetic overflow
L220:
  %t112 = sext i32 %t89 to i64
  %t113 = sext i32 %a1.first.79 to i64
  %t114 = sext i32 %a1.last.81 to i64
  %t115 = icmp slt i64 %t112, %t113
  %t116 = icmp sgt i64 %t112, %t114
  %t117 = or i1 %t115, %t116
  %t118 = icmp slt i64 %t110, %t113
  %t119 = or i1 %t117, %t118
  %t120 = icmp sgt i64 %t110, %t114
  %t121 = or i1 %t119, %t120
  %t122 = icmp sle i64 %t112, %t110
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L221, label %L222, !prof !0
L221:
  br label %L208  ; slice bound outside array
L222:
  %t124 = sub i64 %t112, %t113  ; slice start - array low
  %t125 = sext i64 %t112 to i128
  %t126 = sext i64 %t110 to i128
  %t127 = sub i128 %t126, %t125
  %t128 = add i128 %t127, 1
  %t129 = icmp sgt i128 %t125, %t126
  %t130 = select i1 %t129, i128 0, i128 %t128
  %t131 = trunc i128 %t130 to i64
  %t132 = load {ptr, ptr}, ptr %text_s12043
  %a.data.134 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.136 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %t141 = sext i32 %a1.first.138 to i64
  %t142 = sext i32 %a1.last.140 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = icmp ne i64 %t146, %t131
  br i1 %t147, label %L223, label %L224, !prof !0
L223:
  br label %L208  ; length check failed
L224:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t124  ; &A (component)
  %a.elt.addr.149 = getelementptr inbounds [1 x i8], ptr %a.data.134, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.149, i64 %t131, i1 false)
  ; [sparrow-buffers.adb:143:10]
  ; ASSIGN .Length :=
  %t151 = getelementptr i8, ptr %to_s12042, i64 16  ; field
  %t153 = getelementptr i8, ptr %to_s12042, i64 16  ; field
  %t154 = load i32, ptr %t153  ; .Length
  %t156 = load {ptr, ptr}, ptr %text_s12043
  %a.bounds.157 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %t162 = sext i32 %a1.first.159 to i64
  %t163 = sext i32 %a1.last.161 to i64
  %t164 = sub i64 %t163, %t162
  %t165 = add i64 %t164, 1
  %t166 = icmp sgt i64 %t162, %t163
  %t167 = select i1 %t166, i64 0, i64 %t165
  %t169 = sext i32 %t154 to i64
  %t170 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t169, i64 %t167)
  %t171 = extractvalue {i64, i1} %t170, 0
  %t172 = extractvalue {i64, i1} %t170, 1
  br i1 %t172, label %L225, label %L226, !prof !0
L225:
  br label %L208  ; arithmetic overflow
L226:
  %t175 = sext i32 0 to i64
  %t176 = sext i32 2147483647 to i64
  %t177 = icmp sge i64 %t171, %t175
  %t178 = icmp sle i64 %t171, %t176
  %t179 = and i1 %t177, %t178
  br i1 %t179, label %L228, label %L227, !prof !1
L227:
  br label %L208  ; bound check
L228:
  %t180 = trunc i64 %t171 to i32
  store i32 %t180, ptr %t151  ; assignment
  br label %L212
L214:
  br label %L212
  ; -- END IF
L212:
  ret void
}


; ============================================================
; PROCEDURE Append_Text
  ; [sparrow-buffers.adb:151:4]
; ============================================================
define void @sparrow__buffers__append_text_s3049062459(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %text_s12045 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L230, label %L229, !prof !1  ; stack extent probe
L229:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L230
L230:
  %to_s12044 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12045
  ; [sparrow-buffers.adb:152:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Str (type conversion)
  %t6 = load {ptr, ptr}, ptr %text_s12045
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = icmp sle i32 %a1.first, %a1.last
  %t15 = icmp slt i32 %a1.first, 1
  %t16 = icmp sgt i32 %a1.first, 2147483647
  %t17 = or i1 %t15, %t16  ; low bound outside index subtype
  %t18 = icmp slt i32 %a1.last, 1
  %t19 = icmp sgt i32 %a1.last, 2147483647
  %t20 = or i1 %t18, %t19  ; high bound outside index subtype
  %t21 = or i1 %t17, %t20
  %t22 = and i1 %t14, %t21  ; non-null dim bound outside index subtype
  br i1 %t22, label %L231, label %L232, !prof !0
L231:
  br label %L233
L233:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; array bound outside target index subtype
  unreachable
L232:
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12044, {ptr, ptr} %t6)
  ret void
}


; ============================================================
; PROCEDURE Append
  ; [sparrow-buffers.adb:159:4]
; ============================================================
define void @sparrow__buffers__append_s2228589080(ptr nonnull noalias dereferenceable(21) %p0, i8 %p1) {
entry:
  %byte_s12047 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L235, label %L234, !prof !1  ; stack extent probe
L234:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L235
L235:
  %to_s12046 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %byte_s12047
  ; [sparrow-buffers.adb:160:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t6 = add i32 0, 1
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L237, label %L236, !prof !1
L236:
  br label %L238
L238:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L237:
  call void @sparrow__buffers__reserve_s2906297748(ptr %to_s12046, i32 %t6)
  ; [sparrow-buffers.adb:161:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t14 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %to_s12046)
  %t16 = getelementptr i8, ptr %to_s12046, i64 16  ; field
  %t17 = load i32, ptr %t16  ; .Length
  %t18 = icmp eq i32 %t14, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L240, label %L241  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L240:
  ; [sparrow-buffers.adb:162:10]
  ; ASSIGN .Overflowed :=
  %t22 = getelementptr i8, ptr %to_s12046, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t22  ; assignment
  ; [sparrow-buffers.adb:163:10]
  ; RETURN from Append
  ret void
L241:
  br label %L239
  ; -- END IF
L239:
  ; [sparrow-buffers.adb:166:7]
  ; ASSIGN .Length :=
  %t25 = getelementptr i8, ptr %to_s12046, i64 16  ; field
  %t27 = getelementptr i8, ptr %to_s12046, i64 16  ; field
  %t28 = load i32, ptr %t27  ; .Length
  %t29 = add i32 0, 1
  %t31 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L242, label %L243, !prof !0
L242:
  br label %L238  ; arithmetic overflow
L243:
  %t36 = icmp sge i32 %t32, 0
  %t37 = icmp sle i32 %t32, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L245, label %L244, !prof !1
L244:
  br label %L238  ; bound check
L245:
  store i32 %t32, ptr %t25  ; assignment
  ; [sparrow-buffers.adb:167:7]
  ; ASSIGN indexed/slice :=
  %t40 = getelementptr i8, ptr %to_s12046, i64 0  ; field
  %t41 = load {ptr, ptr}, ptr %t40  ; .Data
  %a.data = extractvalue {ptr, ptr} %t41, 0
  %a.bounds = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t48 = icmp eq ptr %a.data, null
  br i1 %t48, label %L246, label %L247, !prof !0
L246:
  br label %L238  ; access check (null dereference)
L247:
  %t50 = getelementptr i8, ptr %to_s12046, i64 16  ; field
  %t51 = load i32, ptr %t50  ; .Length
  %a.last = sext i32 %t51 to i64
  %t53 = sext i32 %a1.first to i64
  %t54 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t53  ; index - first
  %t56 = sub i64 %t54, %t53
  %t57 = add i64 %t56, 1
  %t58 = icmp slt i64 %t57, 1
  %index.room = select i1 %t58, i64 0, i64 %t57  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L248, label %L249, !prof !0
L248:
  br label %L238  ; index check failed
L249:
  %t61 = sext i32 %t51 to i64
  %t62 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t65 = load i8, ptr %byte_s12047
  ; bound check omitted: the operands confine the value to Char
  store i8 %t65, ptr %a.elt.addr  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append_Integer
  ; [sparrow-buffers.adb:174:4]
; ============================================================
define void @sparrow__buffers__append_integer_s3022890010(ptr nonnull noalias dereferenceable(21) %p0, i64 %p1) {
entry:
  %value_s12049 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L251, label %L250, !prof !1  ; stack extent probe
L250:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L251
L251:
  %to_s12048 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %value_s12049
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-buffers.adb:175:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Decimal_Image (function)
  %t8 = load i64, ptr %value_s12049
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12048, {ptr, ptr} %t9)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Byte
  ; [sparrow-buffers.adb:182:4]
; ============================================================
define i8 @sparrow__buffers__byte_s4106174598(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s12051 = alloca i64
  %shift_s12052 = alloca i32
  store i64 %p0, ptr %value_s12051
  store i32 %p1, ptr %shift_s12052
  ; [sparrow-buffers.adb:183:11]
  ; RETURN from Byte
  ; apply Shift_Right (function)
  %t6 = load i64, ptr %value_s12051
  %t7 = load i32, ptr %shift_s12052, !range !8
  %t8 = call i64 @interfaces__shift_right_s2218569712(i64 %t6, i32 %t7)
  %t9 = add i32 0, 255
  %t11 = sext i32 %t9 to i64
  %t10 = and i64 %t8, %t11
  %t12 = icmp ult i64 %t10, 0
  br i1 %t12, label %L256, label %L254, !prof !0
L254:
  %t13 = icmp ugt i64 %t10, 255
  br i1 %t13, label %L256, label %L255, !prof !0
L256:
  br label %L257
L257:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; 'VAL
  unreachable
L255:
  %t15 = trunc i64 %t10 to i8
  %t18 = zext i8 %t15 to i32
  %t19 = icmp sge i32 %t18, 0
  %t20 = icmp sle i32 %t18, 255
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L259, label %L258, !prof !1
L258:
  br label %L257  ; bound check
L259:
  ret i8 %t15
}


; ============================================================
; PROCEDURE Append_Exactly
  ; [sparrow-buffers.adb:190:4]
; ============================================================
define void @sparrow__buffers__append_exactly_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %bytes_s12055 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L261, label %L260, !prof !1  ; stack extent probe
L260:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L261
L261:
  %to_s12054 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %bytes_s12055
  ; [sparrow-buffers.adb:192:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t7 = load {ptr, ptr}, ptr %bytes_s12055
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = sext i32 %a1.first to i64
  %t14 = sext i32 %a1.last to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %t21 = sext i32 0 to i64
  %t22 = sext i32 2147483647 to i64
  %t23 = icmp sge i64 %t18, %t21
  %t24 = icmp sle i64 %t18, %t22
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L263, label %L262, !prof !1
L262:
  br label %L264
L264:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L263:
  %t27 = trunc i64 %t18 to i32
  call void @sparrow__buffers__reserve_s2906297748(ptr %to_s12054, i32 %t27)
  ; [sparrow-buffers.adb:193:7]
  ; IF statement
  ; -- evaluate condition
  %t29 = load {ptr, ptr}, ptr %bytes_s12055
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  ; apply Capacity (function)
  %t42 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %to_s12054)
  %t44 = getelementptr i8, ptr %to_s12054, i64 16  ; field
  %t45 = load i32, ptr %t44  ; .Length
  %t47 = sub nsw i32 %t42, %t45  ; wrapping here is erroneous or impossible
  %t49 = sext i32 %t47 to i64
  %t48 = icmp sgt i64 %t40, %t49
  %t50 = zext i1 %t48 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L266, label %L267  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L266:
  ; [sparrow-buffers.adb:194:10]
  ; ASSIGN .Overflowed :=
  %t53 = getelementptr i8, ptr %to_s12054, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t53  ; assignment
  ; [sparrow-buffers.adb:195:10]
  ; RETURN from Append_Exactly
  ret void
L267:
  br label %L265
  ; -- END IF
L265:
  ; [sparrow-buffers.adb:198:7]
  ; ASSIGN indexed/slice :=
  %t56 = getelementptr i8, ptr %to_s12054, i64 0  ; field
  %t57 = load {ptr, ptr}, ptr %t56  ; .Data
  %a.data = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = icmp eq ptr %a.data, null
  br i1 %t64, label %L268, label %L269, !prof !0
L268:
  br label %L264  ; access check (null dereference)
L269:
  %t66 = getelementptr i8, ptr %to_s12054, i64 16  ; field
  %t67 = load i32, ptr %t66  ; .Length
  %t68 = add i32 0, 1
  %t70 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t67, i32 %t68)
  %t71 = extractvalue {i32, i1} %t70, 0
  %t72 = extractvalue {i32, i1} %t70, 1
  br i1 %t72, label %L270, label %L271, !prof !0
L270:
  br label %L264  ; arithmetic overflow
L271:
  %t74 = getelementptr i8, ptr %to_s12054, i64 16  ; field
  %t75 = load i32, ptr %t74  ; .Length
  %t77 = load {ptr, ptr}, ptr %bytes_s12055
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t90 = sext i32 %t75 to i64
  %t91 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t90, i64 %t88)
  %t92 = extractvalue {i64, i1} %t91, 0
  %t93 = extractvalue {i64, i1} %t91, 1
  br i1 %t93, label %L272, label %L273, !prof !0
L272:
  br label %L264  ; arithmetic overflow
L273:
  %t94 = sext i32 %t71 to i64
  %t95 = sext i32 %a1.first.61 to i64
  %t96 = sext i32 %a1.last.63 to i64
  %t97 = icmp slt i64 %t94, %t95
  %t98 = icmp sgt i64 %t94, %t96
  %t99 = or i1 %t97, %t98
  %t100 = icmp slt i64 %t92, %t95
  %t101 = or i1 %t99, %t100
  %t102 = icmp sgt i64 %t92, %t96
  %t103 = or i1 %t101, %t102
  %t104 = icmp sle i64 %t94, %t92
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L274, label %L275, !prof !0
L274:
  br label %L264  ; slice bound outside array
L275:
  %t106 = sub i64 %t94, %t95  ; slice start - array low
  %t107 = sext i64 %t94 to i128
  %t108 = sext i64 %t92 to i128
  %t109 = sub i128 %t108, %t107
  %t110 = add i128 %t109, 1
  %t111 = icmp sgt i128 %t107, %t108
  %t112 = select i1 %t111, i128 0, i128 %t110
  %t113 = trunc i128 %t112 to i64
  %t114 = load {ptr, ptr}, ptr %bytes_s12055
  %a.data.116 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.118 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %t123 = sext i32 %a1.first.120 to i64
  %t124 = sext i32 %a1.last.122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = icmp ne i64 %t128, %t113
  br i1 %t129, label %L276, label %L277, !prof !0
L276:
  br label %L264  ; length check failed
L277:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t106  ; &A (component)
  %a.elt.addr.131 = getelementptr inbounds [1 x i8], ptr %a.data.116, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.131, i64 %t113, i1 false)
  ; [sparrow-buffers.adb:199:7]
  ; ASSIGN .Length :=
  %t133 = getelementptr i8, ptr %to_s12054, i64 16  ; field
  %t135 = getelementptr i8, ptr %to_s12054, i64 16  ; field
  %t136 = load i32, ptr %t135  ; .Length
  %t138 = load {ptr, ptr}, ptr %bytes_s12055
  %a.bounds.139 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = sext i32 %a1.first.141 to i64
  %t145 = sext i32 %a1.last.143 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t151 = sext i32 %t136 to i64
  %t152 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t151, i64 %t149)
  %t153 = extractvalue {i64, i1} %t152, 0
  %t154 = extractvalue {i64, i1} %t152, 1
  br i1 %t154, label %L278, label %L279, !prof !0
L278:
  br label %L264  ; arithmetic overflow
L279:
  %t157 = sext i32 0 to i64
  %t158 = sext i32 2147483647 to i64
  %t159 = icmp sge i64 %t153, %t157
  %t160 = icmp sle i64 %t153, %t158
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L281, label %L280, !prof !1
L280:
  br label %L264  ; bound check
L281:
  %t162 = trunc i64 %t153 to i32
  store i32 %t162, ptr %t133  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append_Big_Endian
  ; [sparrow-buffers.adb:206:4]
; ============================================================
define void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull noalias dereferenceable(21) %p0, i16 %p1) {
entry:
  %value_s12057 = alloca i16
  %ss.mark = alloca { ptr, i64, i64 }
  %t8 = alloca [2 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L283, label %L282, !prof !1  ; stack extent probe
L282:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L283
L283:
  %to_s12056 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %value_s12057
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-buffers.adb:207:7]
  ; CALL Append_Exactly
  ; apply Append_Exactly (procedure)
  ; apply Byte (function)
  ; apply Unsigned_64 (type conversion)
  %t9 = load i16, ptr %value_s12057
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t10 = zext i16 %t9 to i64
  %t11 = add i32 0, 8
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L285, label %L284, !prof !1
L284:
  br label %L286
L286:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L285:
  %t18 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t10, i32 %t11)
  %t21 = zext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 255
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L288, label %L287, !prof !1
L287:
  br label %L286  ; bound check
L288:
  %t25 = getelementptr i8, ptr %t8, i32 0
  store i8 %t18, ptr %t25
  ; apply Byte (function)
  ; apply Unsigned_64 (type conversion)
  %t26 = load i16, ptr %value_s12057
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t27 = zext i16 %t26 to i64
  %t28 = add i32 0, 0
  %t31 = icmp sge i32 %t28, 0
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L290, label %L289, !prof !1
L289:
  br label %L286  ; bound check
L290:
  %t34 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t27, i32 %t28)
  %t37 = zext i8 %t34 to i32
  %t38 = icmp sge i32 %t37, 0
  %t39 = icmp sle i32 %t37, 255
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L292, label %L291, !prof !1
L291:
  br label %L286  ; bound check
L292:
  %t41 = getelementptr i8, ptr %t8, i32 1
  store i8 %t34, ptr %t41
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_exactly_s3228682939(ptr %to_s12056, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Append_Big_Endian
  ; [sparrow-buffers.adb:214:4]
; ============================================================
define void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1) {
entry:
  %value_s12059 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %wide_s12060 = alloca i64
  %t10 = alloca [4 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L294, label %L293, !prof !1  ; stack extent probe
L293:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L294
L294:
  %to_s12058 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %value_s12059
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-buffers.adb:215:7]
  ; CONST Wide : i64
  ; apply Unsigned_64 (type conversion)
  %t7 = load i32, ptr %value_s12059
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t8 = zext i32 %t7 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t8, ptr %wide_s12060
  ; [sparrow-buffers.adb:217:7]
  ; CALL Append_Exactly
  ; apply Append_Exactly (procedure)
  ; apply Byte (function)
  %t11 = load i64, ptr %wide_s12060
  %t12 = add i32 0, 24
  %t15 = icmp sge i32 %t12, 0
  %t16 = icmp sle i32 %t12, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L296, label %L295, !prof !1
L295:
  br label %L297
L297:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; bound check
  unreachable
L296:
  %t19 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t11, i32 %t12)
  %t22 = zext i8 %t19 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 255
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L299, label %L298, !prof !1
L298:
  br label %L297  ; bound check
L299:
  %t26 = getelementptr i8, ptr %t10, i32 0
  store i8 %t19, ptr %t26
  ; apply Byte (function)
  %t27 = load i64, ptr %wide_s12060
  %t28 = add i32 0, 16
  %t31 = icmp sge i32 %t28, 0
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L301, label %L300, !prof !1
L300:
  br label %L297  ; bound check
L301:
  %t34 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t27, i32 %t28)
  %t37 = zext i8 %t34 to i32
  %t38 = icmp sge i32 %t37, 0
  %t39 = icmp sle i32 %t37, 255
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L303, label %L302, !prof !1
L302:
  br label %L297  ; bound check
L303:
  %t41 = getelementptr i8, ptr %t10, i32 1
  store i8 %t34, ptr %t41
  ; apply Byte (function)
  %t42 = load i64, ptr %wide_s12060
  %t43 = add i32 0, 8
  %t46 = icmp sge i32 %t43, 0
  %t47 = icmp sle i32 %t43, 2147483647
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L305, label %L304, !prof !1
L304:
  br label %L297  ; bound check
L305:
  %t49 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t42, i32 %t43)
  %t52 = zext i8 %t49 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 255
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L307, label %L306, !prof !1
L306:
  br label %L297  ; bound check
L307:
  %t56 = getelementptr i8, ptr %t10, i32 2
  store i8 %t49, ptr %t56
  ; apply Byte (function)
  %t57 = load i64, ptr %wide_s12060
  %t58 = add i32 0, 0
  %t61 = icmp sge i32 %t58, 0
  %t62 = icmp sle i32 %t58, 2147483647
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L309, label %L308, !prof !1
L308:
  br label %L297  ; bound check
L309:
  %t64 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t57, i32 %t58)
  %t67 = zext i8 %t64 to i32
  %t68 = icmp sge i32 %t67, 0
  %t69 = icmp sle i32 %t67, 255
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L311, label %L310, !prof !1
L310:
  br label %L297  ; bound check
L311:
  %t71 = getelementptr i8, ptr %t10, i32 3
  store i8 %t64, ptr %t71
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 4, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_exactly_s3228682939(ptr %to_s12058, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Append_Big_Endian
  ; [sparrow-buffers.adb:224:4]
; ============================================================
define void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull noalias dereferenceable(21) %p0, i64 %p1) {
entry:
  %value_s12062 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %t8 = alloca [8 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L313, label %L312, !prof !1  ; stack extent probe
L312:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L313
L313:
  %to_s12061 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %value_s12062
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-buffers.adb:225:7]
  ; CALL Append_Exactly
  ; apply Append_Exactly (procedure)
  ; apply Byte (function)
  %t9 = load i64, ptr %value_s12062
  %t10 = add i32 0, 56
  %t13 = icmp sge i32 %t10, 0
  %t14 = icmp sle i32 %t10, 2147483647
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L315, label %L314, !prof !1
L314:
  br label %L316
L316:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L315:
  %t17 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t9, i32 %t10)
  %t20 = zext i8 %t17 to i32
  %t21 = icmp sge i32 %t20, 0
  %t22 = icmp sle i32 %t20, 255
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L318, label %L317, !prof !1
L317:
  br label %L316  ; bound check
L318:
  %t24 = getelementptr i8, ptr %t8, i32 0
  store i8 %t17, ptr %t24
  ; apply Byte (function)
  %t25 = load i64, ptr %value_s12062
  %t26 = add i32 0, 48
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L320, label %L319, !prof !1
L319:
  br label %L316  ; bound check
L320:
  %t32 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t25, i32 %t26)
  %t35 = zext i8 %t32 to i32
  %t36 = icmp sge i32 %t35, 0
  %t37 = icmp sle i32 %t35, 255
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L322, label %L321, !prof !1
L321:
  br label %L316  ; bound check
L322:
  %t39 = getelementptr i8, ptr %t8, i32 1
  store i8 %t32, ptr %t39
  ; apply Byte (function)
  %t40 = load i64, ptr %value_s12062
  %t41 = add i32 0, 40
  %t44 = icmp sge i32 %t41, 0
  %t45 = icmp sle i32 %t41, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L324, label %L323, !prof !1
L323:
  br label %L316  ; bound check
L324:
  %t47 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t40, i32 %t41)
  %t50 = zext i8 %t47 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 255
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L326, label %L325, !prof !1
L325:
  br label %L316  ; bound check
L326:
  %t54 = getelementptr i8, ptr %t8, i32 2
  store i8 %t47, ptr %t54
  ; apply Byte (function)
  %t55 = load i64, ptr %value_s12062
  %t56 = add i32 0, 32
  %t59 = icmp sge i32 %t56, 0
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L328, label %L327, !prof !1
L327:
  br label %L316  ; bound check
L328:
  %t62 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t55, i32 %t56)
  %t65 = zext i8 %t62 to i32
  %t66 = icmp sge i32 %t65, 0
  %t67 = icmp sle i32 %t65, 255
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L330, label %L329, !prof !1
L329:
  br label %L316  ; bound check
L330:
  %t69 = getelementptr i8, ptr %t8, i32 3
  store i8 %t62, ptr %t69
  ; apply Byte (function)
  %t70 = load i64, ptr %value_s12062
  %t71 = add i32 0, 24
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L332, label %L331, !prof !1
L331:
  br label %L316  ; bound check
L332:
  %t77 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t70, i32 %t71)
  %t80 = zext i8 %t77 to i32
  %t81 = icmp sge i32 %t80, 0
  %t82 = icmp sle i32 %t80, 255
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L334, label %L333, !prof !1
L333:
  br label %L316  ; bound check
L334:
  %t84 = getelementptr i8, ptr %t8, i32 4
  store i8 %t77, ptr %t84
  ; apply Byte (function)
  %t85 = load i64, ptr %value_s12062
  %t86 = add i32 0, 16
  %t89 = icmp sge i32 %t86, 0
  %t90 = icmp sle i32 %t86, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L336, label %L335, !prof !1
L335:
  br label %L316  ; bound check
L336:
  %t92 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t85, i32 %t86)
  %t95 = zext i8 %t92 to i32
  %t96 = icmp sge i32 %t95, 0
  %t97 = icmp sle i32 %t95, 255
  %t98 = and i1 %t96, %t97
  br i1 %t98, label %L338, label %L337, !prof !1
L337:
  br label %L316  ; bound check
L338:
  %t99 = getelementptr i8, ptr %t8, i32 5
  store i8 %t92, ptr %t99
  ; apply Byte (function)
  %t100 = load i64, ptr %value_s12062
  %t101 = add i32 0, 8
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L340, label %L339, !prof !1
L339:
  br label %L316  ; bound check
L340:
  %t107 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t100, i32 %t101)
  %t110 = zext i8 %t107 to i32
  %t111 = icmp sge i32 %t110, 0
  %t112 = icmp sle i32 %t110, 255
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L342, label %L341, !prof !1
L341:
  br label %L316  ; bound check
L342:
  %t114 = getelementptr i8, ptr %t8, i32 6
  store i8 %t107, ptr %t114
  ; apply Byte (function)
  %t115 = load i64, ptr %value_s12062
  %t116 = add i32 0, 0
  %t119 = icmp sge i32 %t116, 0
  %t120 = icmp sle i32 %t116, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L344, label %L343, !prof !1
L343:
  br label %L316  ; bound check
L344:
  %t122 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t115, i32 %t116)
  %t125 = zext i8 %t122 to i32
  %t126 = icmp sge i32 %t125, 0
  %t127 = icmp sle i32 %t125, 255
  %t128 = and i1 %t126, %t127
  br i1 %t128, label %L346, label %L345, !prof !1
L345:
  br label %L316  ; bound check
L346:
  %t129 = getelementptr i8, ptr %t8, i32 7
  store i8 %t122, ptr %t129
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 8, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_exactly_s3228682939(ptr %to_s12061, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Overwrite_Big_Endian
  ; [sparrow-buffers.adb:233:4]
; ============================================================
define void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull noalias nocapture dereferenceable(21) %p0, i32 %p1, i32 %p2) {
entry:
  %position_s12064 = alloca i32
  %value_s12065 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %wide_s12066 = alloca i64
  %t48 = alloca [4 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12063 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %position_s12064
  store i32 %p2, ptr %value_s12065
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-buffers.adb:234:7]
  ; CONST Wide : i64
  ; apply Unsigned_64 (type conversion)
  %t7 = load i32, ptr %value_s12065
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t8 = zext i32 %t7 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t8, ptr %wide_s12066
  ; [sparrow-buffers.adb:236:7]
  ; ASSIGN indexed/slice :=
  %t10 = getelementptr i8, ptr %this_s12063, i64 0  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Data
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L349, label %L350, !prof !0
L349:
  br label %L351
L351:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L350:
  %t20 = load i32, ptr %position_s12064, !range !7
  %t21 = load i32, ptr %position_s12064, !range !7
  %t22 = add i32 0, 3
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L352, label %L353, !prof !0
L352:
  br label %L351  ; arithmetic overflow
L353:
  %t27 = sext i32 %t20 to i64
  %t28 = sext i32 %t25 to i64
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %t31 = icmp slt i64 %t27, %t29
  %t32 = icmp sgt i64 %t27, %t30
  %t33 = or i1 %t31, %t32
  %t34 = icmp slt i64 %t28, %t29
  %t35 = or i1 %t33, %t34
  %t36 = icmp sgt i64 %t28, %t30
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i64 %t27, %t28
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L354, label %L355, !prof !0
L354:
  br label %L351  ; slice bound outside array
L355:
  %t40 = sub i64 %t27, %t29  ; slice start - array low
  %t41 = sext i64 %t27 to i128
  %t42 = sext i64 %t28 to i128
  %t43 = sub i128 %t42, %t41
  %t44 = add i128 %t43, 1
  %t45 = icmp sgt i128 %t41, %t42
  %t46 = select i1 %t45, i128 0, i128 %t44
  %t47 = trunc i128 %t46 to i64
  ; apply Byte (function)
  %t49 = load i64, ptr %wide_s12066
  %t50 = add i32 0, 24
  %t53 = icmp sge i32 %t50, 0
  %t54 = icmp sle i32 %t50, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L357, label %L356, !prof !1
L356:
  br label %L351  ; bound check
L357:
  %t56 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t49, i32 %t50)
  %t59 = zext i8 %t56 to i32
  %t60 = icmp sge i32 %t59, 0
  %t61 = icmp sle i32 %t59, 255
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L359, label %L358, !prof !1
L358:
  br label %L351  ; bound check
L359:
  %t63 = getelementptr i8, ptr %t48, i32 0
  store i8 %t56, ptr %t63
  ; apply Byte (function)
  %t64 = load i64, ptr %wide_s12066
  %t65 = add i32 0, 16
  %t68 = icmp sge i32 %t65, 0
  %t69 = icmp sle i32 %t65, 2147483647
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L361, label %L360, !prof !1
L360:
  br label %L351  ; bound check
L361:
  %t71 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t64, i32 %t65)
  %t74 = zext i8 %t71 to i32
  %t75 = icmp sge i32 %t74, 0
  %t76 = icmp sle i32 %t74, 255
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L363, label %L362, !prof !1
L362:
  br label %L351  ; bound check
L363:
  %t78 = getelementptr i8, ptr %t48, i32 1
  store i8 %t71, ptr %t78
  ; apply Byte (function)
  %t79 = load i64, ptr %wide_s12066
  %t80 = add i32 0, 8
  %t83 = icmp sge i32 %t80, 0
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L365, label %L364, !prof !1
L364:
  br label %L351  ; bound check
L365:
  %t86 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t79, i32 %t80)
  %t89 = zext i8 %t86 to i32
  %t90 = icmp sge i32 %t89, 0
  %t91 = icmp sle i32 %t89, 255
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L367, label %L366, !prof !1
L366:
  br label %L351  ; bound check
L367:
  %t93 = getelementptr i8, ptr %t48, i32 2
  store i8 %t86, ptr %t93
  ; apply Byte (function)
  %t94 = load i64, ptr %wide_s12066
  %t95 = add i32 0, 0
  %t98 = icmp sge i32 %t95, 0
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L369, label %L368, !prof !1
L368:
  br label %L351  ; bound check
L369:
  %t101 = call i8 @sparrow__buffers__byte_s4106174598(i64 %t94, i32 %t95)
  %t104 = zext i8 %t101 to i32
  %t105 = icmp sge i32 %t104, 0
  %t106 = icmp sle i32 %t104, 255
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L371, label %L370, !prof !1
L370:
  br label %L351  ; bound check
L371:
  %t108 = getelementptr i8, ptr %t48, i32 3
  store i8 %t101, ptr %t108
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 4, ptr %a1.last.addr.113
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.117 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = sext i32 %a1.first.121 to i64
  %t125 = sext i32 %a1.last.123 to i64
  %t126 = sub i64 %t125, %t124
  %t127 = add i64 %t126, 1
  %t128 = icmp sgt i64 %t124, %t125
  %t129 = select i1 %t128, i64 0, i64 %t127
  %t130 = icmp ne i64 %t129, %t47
  br i1 %t130, label %L372, label %L373, !prof !0
L372:
  br label %L351  ; length check failed
L373:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t40  ; &A (component)
  %a.elt.addr.132 = getelementptr inbounds [1 x i8], ptr %a.data.117, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.132, i64 %t47, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__buffers___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__buffers__free_s2370060905.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__buffers__free_s3262354864.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__buffers__allocate_s2906297748.elab  ; Allocate body elaborated
  store i1 true, ptr @sparrow__buffers__free_s2642611327.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__buffers__clear_s2642611327.elab  ; Clear body elaborated
  store i1 true, ptr @sparrow__buffers__reserve_s2906297748.elab  ; Reserve body elaborated
  store i1 true, ptr @sparrow__buffers__extend_s2906297748.elab  ; Extend body elaborated
  store i1 true, ptr @sparrow__buffers__truncate_s2906297748.elab  ; Truncate body elaborated
  store i1 true, ptr @sparrow__buffers__consume_s2906297748.elab  ; Consume body elaborated
  store i1 true, ptr @sparrow__buffers__append_s3228682939.elab  ; Append body elaborated
  store i1 true, ptr @sparrow__buffers__append_text_s3049062459.elab  ; Append_Text body elaborated
  store i1 true, ptr @sparrow__buffers__append_s2228589080.elab  ; Append body elaborated
  store i1 true, ptr @sparrow__buffers__append_integer_s3022890010.elab  ; Append_Integer body elaborated
  store i1 true, ptr @sparrow__buffers__append_big_endian_s4261311799.elab  ; Append_Big_Endian body elaborated
  store i1 true, ptr @sparrow__buffers__append_big_endian_s3926105193.elab  ; Append_Big_Endian body elaborated
  store i1 true, ptr @sparrow__buffers__append_big_endian_s4262150442.elab  ; Append_Big_Endian body elaborated
  store i1 true, ptr @sparrow__buffers__overwrite_big_endian_s3486034610.elab  ; Overwrite_Big_Endian body elaborated
  store i1 true, ptr @sparrow__buffers.elab  ; Buffers body elaborated
  ret void
}


; String constants
@sparrow__buffers.elab = linkonce_odr global i1 false
@sparrow__buffers__free_s2370060905.elab = linkonce_odr global i1 false
@sparrow__buffers__free_s3262354864.elab = linkonce_odr global i1 false
@sparrow__buffers__valid_s2718500060.elab = linkonce_odr global i1 false
@sparrow__buffers__capacity_s2381659130.elab = linkonce_odr global i1 false
@sparrow__buffers__content_s3334636461.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__buffers__allocate_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__free_s2642611327.elab = linkonce_odr global i1 false
@sparrow__buffers__clear_s2642611327.elab = linkonce_odr global i1 false
@sparrow__buffers__reserve_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__extend_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__truncate_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__consume_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__append_s3228682939.elab = linkonce_odr global i1 false
@sparrow__buffers__append_text_s3049062459.elab = linkonce_odr global i1 false
@sparrow__buffers__append_s2228589080.elab = linkonce_odr global i1 false
@sparrow__buffers__append_integer_s3022890010.elab = linkonce_odr global i1 false
@sparrow__buffers__append_big_endian_s4261311799.elab = linkonce_odr global i1 false
@sparrow__buffers__append_big_endian_s3926105193.elab = linkonce_odr global i1 false
@sparrow__buffers__append_big_endian_s4262150442.elab = linkonce_odr global i1 false
@sparrow__buffers__overwrite_big_endian_s3486034610.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@__ada_pool.sparrow__buffers__string_list_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__string_list_access
@sparrow__buffers__grow_s2906297748.elab = linkonce_odr global i1 false
@sparrow__buffers__byte_s4106174598.elab = linkonce_odr global i1 false
@sparrow__buffers__append_exactly_s3228682939.elab = linkonce_odr global i1 false

  ; [sparrow.ads:54:3]
  ; CONST Version : {ptr, ptr}

; ============================================================
; FUNCTION Truncation
  ; [sparrow.adb:10:3]
; ============================================================
; FUNCTION Floor
  ; [sparrow.adb:24:3]
; ============================================================
; FUNCTION Ceiling
  ; [sparrow.adb:34:3]
; Package body elaboration
define linkonce_odr void @sparrow___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__truncation_s2973613743.elab  ; Truncation body elaborated
  store i1 true, ptr @sparrow__floor_s2973613743.elab  ; Floor body elaborated
  store i1 true, ptr @sparrow__ceiling_s2973613743.elab  ; Ceiling body elaborated
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  ret void
}


; String constants
@sparrow.elab = linkonce_odr global i1 false
@sparrow__floor_s2973613743.elab = linkonce_odr global i1 false
@sparrow__ceiling_s2973613743.elab = linkonce_odr global i1 false
@sparrow__truncation_s2973613743.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L797, label %L796, !prof !1  ; stack extent probe
L796:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L797
L797:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L799, label %L798, !prof !1
L798:
  br label %L800
L800:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L799:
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
define linkonce_odr i64 @interfaces__shift_right_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s11946 = alloca i64
  %amount_s11947 = alloca i32
  store i64 %p0, ptr %value_s11946
  store i32 %p1, ptr %amount_s11947
  ; [turboada-runtime-legacy.ada:79:6]
  ; RETURN from Shift_Right
  ; [turboada-runtime-legacy.ada:79:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11947, !range !8
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L922, label %L923  ; IF expression condition
L922:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L924
L924:
  br label %L921
L923:
  %t12 = load i64, ptr %value_s11946
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s11947, !range !8
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L926, label %L925, !prof !0
L926:
  br label %L927
L927:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L925:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = icmp eq i64 %t22, 0
  br i1 %t24, label %L928, label %L929, !prof !0
L928:
  br label %L927  ; division by zero
L929:
  %t23 = udiv i64 %t12, %t22
  br label %L930
L930:
  br label %L921
L921:
  %t25 = phi i64 [ %t11, %L924 ], [ %t23, %L930 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
