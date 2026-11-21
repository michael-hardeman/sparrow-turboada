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
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare ptr @dlopen (ptr, i32)
declare ptr @dlsym (ptr, ptr)
declare i64 @readlink (ptr, ptr, i64)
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
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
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
; ---- Storage: the general heap, the collection pools, the stack probe,
;      the secondary stack ----
; new returns fresh storage, so it aliases nothing the caller holds.
; This is the storage that belongs to no collection -- the bounds of a
; library-level unconstrained array, and the allocator of a pooled
; collection whose created subtype outgrew the block -- so the only
; exhaustion it can report is the operating system's refusal.  A
; collection's own reservation is @__ada_collection_spare, and a
; collection sized by RM 13.2 'STORAGE_SIZE is counted object by object
; by its own @__rt_sscap global.
define linkonce_odr noalias ptr @__ada_allocate(i64 %size) uwtable {
entry:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %exhausted, label %ok
ok:
  ret ptr %p
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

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

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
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

@__ada_dynamic_self = linkonce_odr constant [15 x i8] c"/proc/self/exe\00"
@__ada_dynamic_join = linkonce_odr constant [5 x i8] c"%s%s\00"
@__ada_dynamic_missing = linkonce_odr constant [34 x i8] c"%s is in none of the libraries %s\00"

define linkonce_odr void @__ada_dynamic_directory(ptr %buffer) nounwind {
entry:
  store i8 0, ptr %buffer
  %length = call i64 @readlink(ptr @__ada_dynamic_self, ptr %buffer, i64 4096)
  %some = icmp sgt i64 %length, 0
  %fits = icmp slt i64 %length, 4096
  %usable = and i1 %some, %fits
  br i1 %usable, label %ended, label %none
ended:
  %end = getelementptr i8, ptr %buffer, i64 %length
  store i8 0, ptr %end
  br label %back
back:
  %at = phi i64 [ %length, %ended ], [ %before, %next ]
  %exhausted = icmp eq i64 %at, 0
  br i1 %exhausted, label %none, label %test
test:
  %before = sub i64 %at, 1
  %byte_at = getelementptr i8, ptr %buffer, i64 %before
  %byte = load i8, ptr %byte_at
  %separates = icmp eq i8 %byte, 47
  br i1 %separates, label %cut, label %next
next:
  br label %back
cut:
  %after = getelementptr i8, ptr %buffer, i64 %at
  store i8 0, ptr %after
  ret void
none:
  store i8 0, ptr %buffer
  ret void
}

define linkonce_odr void @__ada_dynamic_open(ptr %library) nounwind {
entry:
  %directory = alloca [4096 x i8], align 1
  %path = alloca [4096 x i8], align 1
  call void @__ada_dynamic_directory(ptr %directory)
  %files_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 0
  %files = load ptr, ptr %files_at
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %lead = load i8, ptr %directory
  %has_directory = icmp ne i8 %lead, 0
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i_next, %stored ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %one, label %done
one:
  %file_at = getelementptr ptr, ptr %files, i64 %i
  %file = load ptr, ptr %file_at
  %first = load i8, ptr %file
  %absolute = icmp eq i8 %first, 47
  %relative = xor i1 %absolute, true
  %beside = and i1 %relative, %has_directory
  br i1 %beside, label %local, label %system
local:
  %joined = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %path, i64 4096, ptr @__ada_dynamic_join, ptr %directory, ptr %file)
  %near = call ptr @dlopen(ptr %path, i32 2)
  %found_near = icmp ne ptr %near, null
  br i1 %found_near, label %stored, label %system
system:
  %far = call ptr @dlopen(ptr %file, i32 2)
  br label %stored
stored:
  %handle = phi ptr [ %near, %local ], [ %far, %system ]
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  store atomic ptr %handle, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  br label %loop
done:
  ret void
}

define linkonce_odr ptr @__ada_dynamic_find(ptr %library, ptr %name) nounwind {
entry:
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %resolvers_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 2
  %resolvers = load ptr, ptr %resolvers_at
  %resolver_count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 5
  %resolver_count = load i64, ptr %resolver_count_at
  br label %plain
plain:
  %i = phi i64 [ 0, %entry ], [ %i_next, %plain_next ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %plain_one, label %resolve
plain_one:
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  %handle = load atomic ptr, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  %opened = icmp ne ptr %handle, null
  br i1 %opened, label %plain_look, label %plain_next
plain_look:
  %plain_found = call ptr @dlsym(ptr %handle, ptr %name)
  %plain_hit = icmp ne ptr %plain_found, null
  br i1 %plain_hit, label %plain_done, label %plain_next
plain_next:
  br label %plain
plain_done:
  ret ptr %plain_found
resolve:
  br label %resolver
resolver:
  %j = phi i64 [ 0, %resolve ], [ %j_next, %resolver_next ]
  %more_resolvers = icmp slt i64 %j, %resolver_count
  br i1 %more_resolvers, label %resolver_one, label %missing
resolver_one:
  %resolver_name_at = getelementptr ptr, ptr %resolvers, i64 %j
  %resolver_name = load ptr, ptr %resolver_name_at
  %j_next = add i64 %j, 1
  br label %holder
holder:
  %k = phi i64 [ 0, %resolver_one ], [ %k_next, %holder_next ]
  %more_holders = icmp slt i64 %k, %count
  br i1 %more_holders, label %holder_one, label %resolver_next
holder_one:
  %holder_at = getelementptr ptr, ptr %handles, i64 %k
  %holding = load atomic ptr, ptr %holder_at monotonic, align 8
  %k_next = add i64 %k, 1
  %holder_open = icmp ne ptr %holding, null
  br i1 %holder_open, label %holder_look, label %holder_next
holder_look:
  %resolver_function = call ptr @dlsym(ptr %holding, ptr %resolver_name)
  %has_resolver = icmp ne ptr %resolver_function, null
  br i1 %has_resolver, label %ask, label %holder_next
ask:
  %resolved = call ptr %resolver_function(ptr %name)
  %resolved_word = ptrtoint ptr %resolved to i64
  %above_codes = icmp ugt i64 %resolved_word, 3
  %not_all_ones = icmp ne i64 %resolved_word, -1
  %plausible = and i1 %above_codes, %not_all_ones
  br i1 %plausible, label %resolved_done, label %holder_next
resolved_done:
  ret ptr %resolved
holder_next:
  br label %holder
resolver_next:
  br label %resolver
missing:
  ret ptr null
}

define linkonce_odr ptr @__ada_dynamic_bind(ptr %library, ptr %name, ptr %slot) uwtable {
entry:
  %message = alloca [256 x i8], align 1
  %opened_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 6
  %state = load atomic i32, ptr %opened_at acquire, align 4
  %ready = icmp eq i32 %state, 1
  br i1 %ready, label %look, label %claim
claim:
  %swap = cmpxchg ptr %opened_at, i32 0, i32 2 acquire acquire
  %won = extractvalue { i32, i1 } %swap, 1
  br i1 %won, label %open, label %wait
open:
  call void @__ada_dynamic_open(ptr %library)
  store atomic i32 1, ptr %opened_at release, align 4
  br label %look
wait:
  %seen = load atomic i32, ptr %opened_at acquire, align 4
  %settled = icmp eq i32 %seen, 1
  br i1 %settled, label %look, label %pause
pause:
  call void @__ada_cpu_relax()
  br label %wait
look:
  %found = call ptr @__ada_dynamic_find(ptr %library, ptr %name)
  %absent = icmp eq ptr %found, null
  br i1 %absent, label %refuse, label %keep
keep:
  store atomic ptr %found, ptr %slot release, align 8
  ret ptr %found
refuse:
  %spelled_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 3
  %spelled = load ptr, ptr %spelled_at
  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %message, i64 256, ptr @__ada_dynamic_missing, ptr %name, ptr %spelled)
  %length = call i64 @strlen(ptr %message)
  call void @__ada_pend_text(ptr %message, i64 %length)
  %program_error = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %program_error)
  unreachable
}

@sparrow__postgres.dl.file.0 = linkonce_odr constant [11 x i8] c"libpq.so.5\00"
@sparrow__postgres.dl.file.1 = linkonce_odr constant [9 x i8] c"libpq.so\00"
@sparrow__postgres.dl.file.2 = linkonce_odr constant [10 x i8] c"libpq.dll\00"
@sparrow__postgres.dl.file.3 = linkonce_odr constant [14 x i8] c"libpq.5.dylib\00"
@sparrow__postgres.dl.spelled = linkonce_odr constant [47 x i8] c"libpq.so.5, libpq.so, libpq.dll, libpq.5.dylib\00"
@sparrow__postgres.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__postgres.dl.file.0, ptr @sparrow__postgres.dl.file.1, ptr @sparrow__postgres.dl.file.2, ptr @sparrow__postgres.dl.file.3]
@sparrow__postgres.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__postgres.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__postgres.dl.files, ptr @sparrow__postgres.dl.handles, ptr null, ptr @sparrow__postgres.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__postgres__pqerrormessage_s2657558939.name = linkonce_odr constant [15 x i8] c"PQerrorMessage\00"
@sparrow__postgres__pqerrormessage_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqerrormessage_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqerrormessage_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqerrormessage_s2657558939.name, ptr @sparrow__postgres__pqerrormessage_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__postgres__pqcmdtuples_s2657558939.name = linkonce_odr constant [12 x i8] c"PQcmdTuples\00"
@sparrow__postgres__pqcmdtuples_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqcmdtuples_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqcmdtuples_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqcmdtuples_s2657558939.name, ptr @sparrow__postgres__pqcmdtuples_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__postgres__pqresultstatus_s2296585664.name = linkonce_odr constant [15 x i8] c"PQresultStatus\00"
@sparrow__postgres__pqresultstatus_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqresultstatus_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqresultstatus_s2296585664.name, ptr @sparrow__postgres__pqresultstatus_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqresulterrorfield_s3292390774.name = linkonce_odr constant [19 x i8] c"PQresultErrorField\00"
@sparrow__postgres__pqresulterrorfield_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.name, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__postgres__pqclear_s3976579171.name = linkonce_odr constant [8 x i8] c"PQclear\00"
@sparrow__postgres__pqclear_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__postgres__pqclear_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqclear_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqclear_s3976579171.name, ptr @sparrow__postgres__pqclear_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__postgres__pqexec_s3188122551.name = linkonce_odr constant [7 x i8] c"PQexec\00"
@sparrow__postgres__pqexec_s3188122551.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqexec_s3188122551(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqexec_s3188122551.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqexec_s3188122551.name, ptr @sparrow__postgres__pqexec_s3188122551.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1)
  ret i64 %result
}

@sparrow__postgres__pqntuples_s2296585664.name = linkonce_odr constant [10 x i8] c"PQntuples\00"
@sparrow__postgres__pqntuples_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqntuples_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqntuples_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqntuples_s2296585664.name, ptr @sparrow__postgres__pqntuples_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqnfields_s2296585664.name = linkonce_odr constant [10 x i8] c"PQnfields\00"
@sparrow__postgres__pqnfields_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqnfields_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqnfields_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqnfields_s2296585664.name, ptr @sparrow__postgres__pqnfields_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqfname_s3292390774.name = linkonce_odr constant [8 x i8] c"PQfname\00"
@sparrow__postgres__pqfname_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqfname_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqfname_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqfname_s3292390774.name, ptr @sparrow__postgres__pqfname_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__postgres__pqftype_s2986381035.name = linkonce_odr constant [8 x i8] c"PQftype\00"
@sparrow__postgres__pqftype_s2986381035.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqftype_s2986381035(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqftype_s2986381035.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqftype_s2986381035.name, ptr @sparrow__postgres__pqftype_s2986381035.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__postgres__pqgetisnull_s3011166630.name = linkonce_odr constant [12 x i8] c"PQgetisnull\00"
@sparrow__postgres__pqgetisnull_s3011166630.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqgetisnull_s3011166630(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetisnull_s3011166630.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetisnull_s3011166630.name, ptr @sparrow__postgres__pqgetisnull_s3011166630.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__postgres__pqgetlength_s3011166630.name = linkonce_odr constant [12 x i8] c"PQgetlength\00"
@sparrow__postgres__pqgetlength_s3011166630.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqgetlength_s3011166630(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetlength_s3011166630.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetlength_s3011166630.name, ptr @sparrow__postgres__pqgetlength_s3011166630.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__postgres__pqgetvalue_s3837083093.name = linkonce_odr constant [11 x i8] c"PQgetvalue\00"
@sparrow__postgres__pqgetvalue_s3837083093.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqgetvalue_s3837083093(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetvalue_s3837083093.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetvalue_s3837083093.name, ptr @sparrow__postgres__pqgetvalue_s3837083093.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i64 %result
}

@sparrow__postgres__pqlibversion_s3548187960.name = linkonce_odr constant [13 x i8] c"PQlibVersion\00"
@sparrow__postgres__pqlibversion_s3548187960.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqlibversion_s3548187960() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqlibversion_s3548187960.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqlibversion_s3548187960.name, ptr @sparrow__postgres__pqlibversion_s3548187960.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target()
  ret i32 %result
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__postgres__connection_error = linkonce_odr constant [34 x i8] c"SPARROW.POSTGRES.CONNECTION_ERROR\00"
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.sparrow__postgres__migrations__migration_error = linkonce_odr constant [44 x i8] c"SPARROW.POSTGRES.MIGRATIONS.MIGRATION_ERROR\00"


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

  ; [sparrow-postgres-migrations.ads:20:4]
  ; CONST No_Steps : {ptr, ptr}
@sparrow__postgres__migrations__no_steps = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-postgres-migrations.adb:7:4]
  ; CONST Lock_Key : {ptr, ptr}
@sparrow__postgres__migrations__lock_key.data = linkonce_odr constant [19 x i8] c"8318268811227849076"
@sparrow__postgres__migrations__lock_key.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 19 }
@sparrow__postgres__migrations__lock_key = linkonce_odr constant {ptr, ptr} { ptr @sparrow__postgres__migrations__lock_key.data, ptr @sparrow__postgres__migrations__lock_key.bounds }

; ============================================================
; FUNCTION Image
  ; [sparrow-postgres-migrations.adb:9:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__migrations__image_s4000210170(i32 %p0) inlinehint {
entry:
  %value_s12702 = alloca i32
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
  store i32 %p0, ptr %value_s12702
  ; [sparrow-postgres-migrations.adb:9:75]
  ; RETURN from Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %value_s12702, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  %t7 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = sext i32 %a1.first to i64
  %t15 = sext i32 %a1.last to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Must
  ; [sparrow-postgres-migrations.adb:12:4]
; ============================================================
define void @sparrow__postgres__migrations__must_s2870316667(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %sql_s12705 = alloca {ptr, ptr}
  %what_s12706 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %result_s12707 = alloca [27 x i8], align 8  ; record type
  %ss.mark.99 = alloca { ptr, i64, i64 }
  %reason_s12708 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L4, label %L3, !prof !1  ; stack extent probe
L3:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L4
L4:
  %this_s12704 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12705
  store {ptr, ptr} %p2, ptr %what_s12706
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres-migrations.adb:13:7]
  ; VAR Result : ptr
  %t7 = getelementptr i8, ptr %result_s12707, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 27, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %result_s12707, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Succeeded default
  store i8 0, ptr %t10
  %t14 = sext i32 1 to i64
  %t15 = sext i32 5 to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t22 = sext i32 1 to i64
  %t23 = sext i32 5 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 1 to i64
  %t29 = sext i32 5 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = sext i32 1 to i64
  %t35 = sext i32 5 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = icmp ne i64 %t33, 0
  %t41 = icmp ne i64 %t19, 0
  %t42 = or i1 %t40, %t41
  %t43 = icmp ne i64 %t27, %t39
  %t44 = and i1 %t43, %t42
  br i1 %t44, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; length check failed
  unreachable
L6:
  %t48 = icmp ne i32 1, 1
  br i1 %t48, label %L8, label %L9, !prof !0
L8:
  br label %L7  ; record component array default does not slide
L9:
  %t49 = getelementptr i8, ptr %t8, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t50 = add i32 0, 1
  %t53 = icmp sge i32 %t50, 1
  %t54 = icmp sle i32 %t50, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L11, label %L10, !prof !1
L10:
  br label %L7  ; bound check
L11:
  %t56 = getelementptr i8, ptr %t8, i64 6  ; First_Field default
  store i32 %t50, ptr %t56
  %t57 = add i32 0, 0
  %t60 = icmp sge i32 %t57, 0
  %t61 = icmp sle i32 %t57, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L13, label %L12, !prof !1
L12:
  br label %L7  ; bound check
L13:
  %t63 = getelementptr i8, ptr %t8, i64 10  ; Row_Count default
  store i32 %t57, ptr %t63
  %t64 = add i32 0, 0
  %t67 = icmp sge i32 %t64, 0
  %t68 = icmp sle i32 %t64, 2147483647
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L15, label %L14, !prof !1
L14:
  br label %L7  ; bound check
L15:
  %t70 = getelementptr i8, ptr %t8, i64 14  ; Column_Count default
  store i32 %t64, ptr %t70
  %t71 = add i32 0, 0
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L17, label %L16, !prof !1
L16:
  br label %L7  ; bound check
L17:
  %t77 = getelementptr i8, ptr %t8, i64 18  ; Affected_Rows default
  store i32 %t71, ptr %t77
  %t78 = add i32 0, 0
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L19, label %L18, !prof !1
L18:
  br label %L7  ; bound check
L19:
  %t84 = getelementptr i8, ptr %t8, i64 22  ; First_Name default
  store i32 %t78, ptr %t84
  %t86 = getelementptr i8, ptr %t8, i64 26  ; As_Text default
  store i8 0, ptr %t86
  ; [sparrow-postgres-migrations.adb:15:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t90 = load {ptr, ptr}, ptr %sql_s12705
  call void @sparrow__postgres__run_script_s4263024952(ptr %this_s12704, {ptr, ptr} %t90, ptr %result_s12707)
  ; [sparrow-postgres-migrations.adb:16:7]
  ; IF statement
  ; -- evaluate condition
  %t93 = getelementptr i8, ptr %result_s12707, i64 0  ; field
  %t94 = load i8, ptr %t93  ; .Succeeded
  %t96 = icmp ne i8 %t94, 0
  %t97 = xor i1 %t96, 1
  %t95 = zext i1 %t97 to i8
  %t98 = icmp ne i8 %t95, 0
  br i1 %t98, label %L21, label %L22  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L21:
  ; [sparrow-postgres-migrations.adb:17:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.100 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.100, ptr %ss.mark.99
  ; [sparrow-postgres-migrations.adb:18:13]
  ; CONST Reason : {ptr, ptr}
  ; apply Last_Failure (function)
  %t102 = call {ptr, ptr} @sparrow__postgres__last_failure_s3270646737(ptr %this_s12704)
  store {ptr, ptr} %t102, ptr %reason_s12708  ; the object IS the result
  ; [sparrow-postgres-migrations.adb:20:13]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t104 = getelementptr [8 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t104, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__postgres__run_script_s4263024952(ptr %this_s12704, {ptr, ptr} %fat, ptr %result_s12707)
  ; [sparrow-postgres-migrations.adb:21:13]
  ; RAISE sparrow__postgres__migrations__migration_error
  ; apply To_String (function)
  %t108 = load {ptr, ptr}, ptr %what_s12706
  %t109 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %t109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr @.bnd2, 1
  %t112 = load {ptr, ptr}, ptr %reason_s12708
  %a.bounds = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t108, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %fat.111, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %a.data.124 = extractvalue {ptr, ptr} %fat.111, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %a.data.130 = extractvalue {ptr, ptr} %t112, 0
  %t131 = sext i32 %a1.first to i64
  %t132 = sext i32 %a1.last to i64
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
  %t152 = select i1 %t151, i32 %a1.first.121, i32 %a1.first  ; result low (null-left → right's low)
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
  br i1 %t164, label %L23, label %L24, !prof !0
L23:
  br label %L7  ; catenation result upper bound exceeds index subtype
L24:
  %a.block.bytes = add i64 %t150, 8  ; bounds and elements together
  %a.bounds.166 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.167 = getelementptr i8, ptr %a.bounds.166, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.167, ptr %a.data, i64 %t136, i1 false)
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
  %t176 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.175)
  call void @__ada_pend_message({ptr, ptr} %t176)
  %t177 = ptrtoint ptr @__exc.sparrow__postgres__migrations__migration_error to i64
  call void @__ada_raise(i64 %t177)  ; raise statement
  unreachable
L22:
  br label %L20
  ; -- END IF
L20:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Scalar
  ; [sparrow-postgres-migrations.adb:27:4]
; ============================================================
define i32 @sparrow__postgres__migrations__scalar_s2741468212(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %sql_s12711 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %result_s12712 = alloca [27 x i8], align 8  ; record type
  %t127 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L26, label %L25, !prof !1  ; stack extent probe
L25:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L26
L26:
  %this_s12710 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12711
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres-migrations.adb:28:7]
  ; VAR Result : ptr
  %t7 = getelementptr i8, ptr %result_s12712, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 27, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %result_s12712, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Succeeded default
  store i8 0, ptr %t10
  %t14 = sext i32 1 to i64
  %t15 = sext i32 5 to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t22 = sext i32 1 to i64
  %t23 = sext i32 5 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 1 to i64
  %t29 = sext i32 5 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = sext i32 1 to i64
  %t35 = sext i32 5 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = icmp ne i64 %t33, 0
  %t41 = icmp ne i64 %t19, 0
  %t42 = or i1 %t40, %t41
  %t43 = icmp ne i64 %t27, %t39
  %t44 = and i1 %t43, %t42
  br i1 %t44, label %L27, label %L28, !prof !0
L27:
  br label %L29
L29:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; length check failed
  unreachable
L28:
  %t48 = icmp ne i32 1, 1
  br i1 %t48, label %L30, label %L31, !prof !0
L30:
  br label %L29  ; record component array default does not slide
L31:
  %t49 = getelementptr i8, ptr %t8, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t50 = add i32 0, 1
  %t53 = icmp sge i32 %t50, 1
  %t54 = icmp sle i32 %t50, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L33, label %L32, !prof !1
L32:
  br label %L29  ; bound check
L33:
  %t56 = getelementptr i8, ptr %t8, i64 6  ; First_Field default
  store i32 %t50, ptr %t56
  %t57 = add i32 0, 0
  %t60 = icmp sge i32 %t57, 0
  %t61 = icmp sle i32 %t57, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L35, label %L34, !prof !1
L34:
  br label %L29  ; bound check
L35:
  %t63 = getelementptr i8, ptr %t8, i64 10  ; Row_Count default
  store i32 %t57, ptr %t63
  %t64 = add i32 0, 0
  %t67 = icmp sge i32 %t64, 0
  %t68 = icmp sle i32 %t64, 2147483647
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L37, label %L36, !prof !1
L36:
  br label %L29  ; bound check
L37:
  %t70 = getelementptr i8, ptr %t8, i64 14  ; Column_Count default
  store i32 %t64, ptr %t70
  %t71 = add i32 0, 0
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L39, label %L38, !prof !1
L38:
  br label %L29  ; bound check
L39:
  %t77 = getelementptr i8, ptr %t8, i64 18  ; Affected_Rows default
  store i32 %t71, ptr %t77
  %t78 = add i32 0, 0
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L41, label %L40, !prof !1
L40:
  br label %L29  ; bound check
L41:
  %t84 = getelementptr i8, ptr %t8, i64 22  ; First_Name default
  store i32 %t78, ptr %t84
  %t86 = getelementptr i8, ptr %t8, i64 26  ; As_Text default
  store i8 0, ptr %t86
  ; [sparrow-postgres-migrations.adb:30:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t90 = load {ptr, ptr}, ptr %sql_s12711
  call void @sparrow__postgres__run_script_s4263024952(ptr %this_s12710, {ptr, ptr} %t90, ptr %result_s12712)
  ; [sparrow-postgres-migrations.adb:31:7]
  ; IF statement
  ; -- evaluate condition
  %t93 = getelementptr i8, ptr %result_s12712, i64 0  ; field
  %t94 = load i8, ptr %t93  ; .Succeeded
  %t96 = icmp ne i8 %t94, 0
  %t97 = xor i1 %t96, 1
  %t95 = zext i1 %t97 to i8
  %t98 = icmp ne i8 %t95, 0
  br label %Lorelse_check45
Lorelse_check45:
  br i1 %t98, label %Lorelse_done44, label %Lorelse_right43
Lorelse_right43:
  %t100 = getelementptr i8, ptr %result_s12712, i64 10  ; field
  %t101 = load i32, ptr %t100  ; .Row_Count
  %t102 = add i32 0, 0
  %t103 = icmp eq i32 %t101, %t102
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_merge46
Lorelse_merge46:
  br label %Lorelse_done44
Lorelse_done44:
  %t106 = phi i1 [ true, %Lorelse_check45 ], [ %t105, %Lorelse_merge46 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L47, label %L48  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L47:
  ; [sparrow-postgres-migrations.adb:32:10]
  ; RETURN from Scalar
  %t109 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t109
L48:
  br label %L42
  ; -- END IF
L42:
  ; [sparrow-postgres-migrations.adb:34:7]
  ; RETURN from Scalar
  ; apply NATURAL (type conversion)
  ; apply Value (function)
  ; apply Str (type conversion)
  ; apply Text (function)
  ; apply Field_At (function)
  %t114 = add i32 0, 1
  %t117 = icmp sge i32 %t114, 1
  %t118 = icmp sle i32 %t114, 2147483647
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L50, label %L49, !prof !1
L49:
  br label %L29  ; bound check
L50:
  %t120 = add i32 0, 1
  %t123 = icmp sge i32 %t120, 1
  %t124 = icmp sle i32 %t120, 2147483647
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L52, label %L51, !prof !1
L51:
  br label %L29  ; bound check
L52:
  %t126 = call i64 @sparrow__postgres__field_at_s2571443234(ptr %this_s12710, ptr %result_s12712, i32 %t114, i32 %t120)
  store i64 %t126, ptr %t127, align 8
  %t128 = call {ptr, ptr} @sparrow__postgres__text_s4031647431(ptr %this_s12710, ptr %t127)
  %a.bounds = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t136 = icmp sle i32 %a1.first, %a1.last
  %t137 = icmp slt i32 %a1.first, 1
  %t138 = icmp sgt i32 %a1.first, 2147483647
  %t139 = or i1 %t137, %t138  ; low bound outside index subtype
  %t140 = icmp slt i32 %a1.last, 1
  %t141 = icmp sgt i32 %a1.last, 2147483647
  %t142 = or i1 %t140, %t141  ; high bound outside index subtype
  %t143 = or i1 %t139, %t142
  %t144 = and i1 %t136, %t143  ; non-null dim bound outside index subtype
  br i1 %t144, label %L53, label %L54, !prof !0
L53:
  br label %L29  ; array bound outside target index subtype
L54:
  %t145 = call i64 @sparrow__strings__value_s3864825756({ptr, ptr} %t128)
  %t148 = sext i32 0 to i64
  %t149 = sext i32 2147483647 to i64
  %t150 = icmp sge i64 %t145, %t148
  %t151 = icmp sle i64 %t145, %t149
  %t152 = and i1 %t150, %t151
  br i1 %t152, label %L56, label %L55, !prof !1
L55:
  br label %L29  ; bound check
L56:
  %t153 = trunc i64 %t145 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held.154 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.154)  ; leaving every secondary stack master
  ret i32 %t153
}


; ============================================================
; FUNCTION Version
  ; [sparrow-postgres-migrations.adb:37:4]
; ============================================================
define i32 @sparrow__postgres__migrations__version_s2947844262(ptr nonnull noalias dereferenceable(643) %p0) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L58, label %L57, !prof !1  ; stack extent probe
L57:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L58
L58:
  %this_s12713 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres-migrations.adb:38:14]
  ; RETURN from Version
  ; apply Scalar (function)
  %t8 = getelementptr [70 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %t11 = getelementptr [51 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd4, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %a.data.25 = extractvalue {ptr, ptr} %fat.13, 0
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = sext i32 %a1.first.22 to i64
  %t33 = sext i32 %a1.last.24 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = add i64 %t31, %t37
  %t39 = icmp eq i64 %t31, 0
  %t40 = select i1 %t39, i32 %a1.first.22, i32 %a1.first  ; result low (null-left → right's low)
  %t41 = sext i32 %t40 to i64
  %t42 = add i64 %t41, %t38
  %t43 = sub i64 %t42, 1  ; low + total_len - 1
  %t44 = sext i32 %a1.last.24 to i64
  %t45 = select i1 %t39, i64 %t44, i64 %t43  ; result high (null-left → right's high)
  %t46 = icmp ne i64 %t38, 0
  %t48 = sext i32 2147483647 to i64
  %t49 = icmp sgt i64 %t45, %t48
  %t50 = and i1 %t49, %t46  ; upper-bound check (non-null result)
  br i1 %t50, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t51)  ; catenation result upper bound exceeds index subtype
  unreachable
L60:
  %a.block.bytes = add i64 %t38, 8  ; bounds and elements together
  %a.bounds.53 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.54 = getelementptr i8, ptr %a.bounds.53, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.54, ptr %a.data, i64 %t31, i1 false)
  %t55 = getelementptr i8, ptr %a.data.54, i64 %t31
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %a.data.25, i64 %t37, i1 false)
  %t56 = trunc i64 %t45 to i32
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  store i32 %t40, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  store i32 %t56, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %a.data.54, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %a.bounds.53, 1
  %t61 = call i32 @sparrow__postgres__migrations__scalar_s2741468212(ptr %this_s12713, {ptr, ptr} %fat.60)
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t61
}


; ============================================================
; PROCEDURE Apply
  ; [sparrow-postgres-migrations.adb:41:4]
; ============================================================
define void @sparrow__postgres__migrations__apply_s3422923412(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %steps_s12715 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %current_s12716 = alloca i32
  %each__component_s12717 = alloca ptr  ; the component this iteration names
  %t145 = alloca i64  ; which component the iteration is at
  %ss.mark.165 = alloca { ptr, i64, i64 }
  %ss.mark.167 = alloca { ptr, i64, i64 }
  %number_s12719 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L63, label %L62, !prof !1  ; stack extent probe
L62:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L63
L63:
  %this_s12714 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %steps_s12715
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres-migrations.adb:42:7]
  ; VAR Current : i32
  ; [sparrow-postgres-migrations.adb:44:7]
  ; CALL Check_Order
  ; apply Check_Order (procedure)
  %t7 = load {ptr, ptr}, ptr %steps_s12715
  call void @sparrow__migrations__check_order_s2291904442({ptr, ptr} %t7)
  ; [sparrow-postgres-migrations.adb:45:7]
  ; CALL Must
  ; apply Must (procedure)
  %t9 = getelementptr [36 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  %t12 = load {ptr, ptr}, ptr @sparrow__postgres__migrations__lock_key
  %t13 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd6, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.22 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %a.data.27 = extractvalue {ptr, ptr} %t12, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %fat.15, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %a.data.33 = extractvalue {ptr, ptr} %fat.15, 0
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = sext i32 %a1.first.24 to i64
  %t41 = sext i32 %a1.last.26 to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = add i64 %t39, %t45
  %t47 = sext i32 %a1.first.30 to i64
  %t48 = sext i32 %a1.last.32 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = add i64 %t46, %t52
  %t54 = icmp eq i64 %t39, 0
  %t55 = select i1 %t54, i32 %a1.first.24, i32 %a1.first  ; result low (null-left → right's low)
  %t56 = icmp eq i64 %t46, 0
  %t57 = select i1 %t56, i32 %a1.first.30, i32 %t55  ; result low (null-left → right's low)
  %t58 = sext i32 %t57 to i64
  %t59 = add i64 %t58, %t53
  %t60 = sub i64 %t59, 1  ; low + total_len - 1
  %t61 = sext i32 %a1.last.32 to i64
  %t62 = select i1 %t56, i64 %t61, i64 %t60  ; result high (null-left → right's high)
  %t63 = icmp ne i64 %t53, 0
  %t65 = sext i32 2147483647 to i64
  %t66 = icmp sgt i64 %t62, %t65
  %t67 = and i1 %t66, %t63  ; upper-bound check (non-null result)
  br i1 %t67, label %L64, label %L65, !prof !0
L64:
  br label %L66
L66:
  %t68 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t68)  ; catenation result upper bound exceeds index subtype
  unreachable
L65:
  %a.block.bytes = add i64 %t53, 8  ; bounds and elements together
  %a.bounds.70 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.71 = getelementptr i8, ptr %a.bounds.70, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.71, ptr %a.data, i64 %t39, i1 false)
  %t72 = getelementptr i8, ptr %a.data.71, i64 %t39
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.27, i64 %t45, i1 false)
  %t73 = add i64 %t39, %t45  ; past operand 2
  %t74 = getelementptr i8, ptr %a.data.71, i64 %t73
  call void @llvm.memcpy.p0.p0.i64(ptr %t74, ptr %a.data.33, i64 %t52, i1 false)
  %t75 = trunc i64 %t62 to i32
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  store i32 %t57, ptr %a1.first.addr.76
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  store i32 %t75, ptr %a1.last.addr.77
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.71, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.70, 1
  %t80 = getelementptr [25 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr @.bnd7, 1
  call void @sparrow__postgres__migrations__must_s2870316667(ptr %this_s12714, {ptr, ptr} %fat.79, {ptr, ptr} %fat.82)
  ; [sparrow-postgres-migrations.adb:46:7]
  ; CALL Must
  ; apply Must (procedure)
  %t84 = getelementptr [44 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd8, 1
  %t87 = getelementptr [73 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd9, 1
  %a.bounds.90 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 0
  %a1.first.92 = load i32, ptr %a1.first.addr.91
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  %a.data.95 = extractvalue {ptr, ptr} %fat.86, 0
  %a.bounds.96 = extractvalue {ptr, ptr} %fat.89, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %a.data.101 = extractvalue {ptr, ptr} %fat.89, 0
  %t102 = sext i32 %a1.first.92 to i64
  %t103 = sext i32 %a1.last.94 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %t108 = sext i32 %a1.first.98 to i64
  %t109 = sext i32 %a1.last.100 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = add i64 %t107, %t113
  %t115 = icmp eq i64 %t107, 0
  %t116 = select i1 %t115, i32 %a1.first.98, i32 %a1.first.92  ; result low (null-left → right's low)
  %t117 = sext i32 %t116 to i64
  %t118 = add i64 %t117, %t114
  %t119 = sub i64 %t118, 1  ; low + total_len - 1
  %t120 = sext i32 %a1.last.100 to i64
  %t121 = select i1 %t115, i64 %t120, i64 %t119  ; result high (null-left → right's high)
  %t122 = icmp ne i64 %t114, 0
  %t124 = sext i32 2147483647 to i64
  %t125 = icmp sgt i64 %t121, %t124
  %t126 = and i1 %t125, %t122  ; upper-bound check (non-null result)
  br i1 %t126, label %L67, label %L68, !prof !0
L67:
  br label %L66  ; catenation result upper bound exceeds index subtype
L68:
  %a.block.bytes.127 = add i64 %t114, 8  ; bounds and elements together
  %a.bounds.128 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.127)
  %a.data.129 = getelementptr i8, ptr %a.bounds.128, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.129, ptr %a.data.95, i64 %t107, i1 false)
  %t130 = getelementptr i8, ptr %a.data.129, i64 %t107
  call void @llvm.memcpy.p0.p0.i64(ptr %t130, ptr %a.data.101, i64 %t113, i1 false)
  %t131 = trunc i64 %t121 to i32
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  store i32 %t116, ptr %a1.first.addr.132
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.128, i32 1
  store i32 %t131, ptr %a1.last.addr.133
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %a.data.129, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr %a.bounds.128, 1
  %t136 = getelementptr [36 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.137 = insertvalue {ptr, ptr} undef, ptr %t136, 0
  %fat.138 = insertvalue {ptr, ptr} %fat.data.137, ptr @.bnd10, 1
  call void @sparrow__postgres__migrations__must_s2870316667(ptr %this_s12714, {ptr, ptr} %fat.135, {ptr, ptr} %fat.138)
  ; [sparrow-postgres-migrations.adb:49:7]
  ; ASSIGN Current :=
  ; apply Scalar (function)
  %t140 = getelementptr [61 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr @.bnd11, 1
  %t143 = call i32 @sparrow__postgres__migrations__scalar_s2741468212(ptr %this_s12714, {ptr, ptr} %fat.142)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t143, ptr %current_s12716  ; assignment
  ; [sparrow-postgres-migrations.adb:50:7]
  ; FOR Each OF  ... LOOP
  ; -- where the component Each names lives
  ; -- the array, evaluated once
  %t146 = load {ptr, ptr}, ptr %steps_s12715
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = sext i32 %a1.first.150 to i64
  %t154 = sext i32 %a1.last.152 to i64
  %t155 = sub i64 %t154, %t153
  %t156 = add i64 %t155, 1
  %t157 = icmp sgt i64 %t153, %t154
  %t158 = select i1 %t157, i64 0, i64 %t156
  %Each.last = sub i64 %t158, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Each.none = icmp sle i64 %t158, 0
  br i1 %Each.none, label %L72, label %L69, !prof !5  ; -> loop.exit / loop.init
L69:
  store i64 0, ptr %t145
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L70
L70:
  %t163 = load i64, ptr %t145
  %a.elt.addr = getelementptr inbounds [20 x i8], ptr %a.data.147, i64 %t163  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %each__component_s12717  ; the component this iteration names
  %ss.mark.entry.166 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.166, ptr %ss.mark.165
  ; [sparrow-postgres-migrations.adb:51:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.168 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.168, ptr %ss.mark.167
  ; [sparrow-postgres-migrations.adb:52:13]
  ; CONST Number : i32
  ; apply Version (function)
  %t169 = load ptr, ptr %each__component_s12717  ; renamed address
  %t170 = call i32 @sparrow__migrations__version_s3971421031(ptr %t169)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t170, ptr %number_s12719
  ; [sparrow-postgres-migrations.adb:54:13]
  ; IF statement
  ; -- evaluate condition
  %t171 = load i32, ptr %number_s12719, !range !8
  %t172 = load i32, ptr %current_s12716, !range !7
  %t173 = icmp sgt i32 %t171, %t172
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L74, label %L75  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L74:
  ; [sparrow-postgres-migrations.adb:55:16]
  ; CALL Must
  ; apply Must (procedure)
  ; apply Sql (function)
  %t177 = load ptr, ptr %each__component_s12717  ; renamed address
  %t178 = call {ptr, ptr} @sparrow__migrations__sql_s3075684652(ptr %t177)
  %t179 = getelementptr [10 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.180 = insertvalue {ptr, ptr} undef, ptr %t179, 0
  %fat.181 = insertvalue {ptr, ptr} %fat.data.180, ptr @.bnd12, 1
  ; apply Image (function)
  %t182 = load i32, ptr %number_s12719, !range !8
  %t183 = call {ptr, ptr} @sparrow__postgres__migrations__image_s4000210170(i32 %t182)
  %a.bounds.184 = extractvalue {ptr, ptr} %fat.181, 1
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.184, i32 0
  %a1.first.186 = load i32, ptr %a1.first.addr.185
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.184, i32 1
  %a1.last.188 = load i32, ptr %a1.last.addr.187
  %a.data.189 = extractvalue {ptr, ptr} %fat.181, 0
  %a.bounds.190 = extractvalue {ptr, ptr} %t183, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 0
  %a1.first.192 = load i32, ptr %a1.first.addr.191
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.194 = load i32, ptr %a1.last.addr.193
  %a.data.195 = extractvalue {ptr, ptr} %t183, 0
  %t196 = sext i32 %a1.first.186 to i64
  %t197 = sext i32 %a1.last.188 to i64
  %t198 = sub i64 %t197, %t196
  %t199 = add i64 %t198, 1
  %t200 = icmp sgt i64 %t196, %t197
  %t201 = select i1 %t200, i64 0, i64 %t199
  %t202 = sext i32 %a1.first.192 to i64
  %t203 = sext i32 %a1.last.194 to i64
  %t204 = sub i64 %t203, %t202
  %t205 = add i64 %t204, 1
  %t206 = icmp sgt i64 %t202, %t203
  %t207 = select i1 %t206, i64 0, i64 %t205
  %t208 = add i64 %t201, %t207
  %t209 = icmp eq i64 %t201, 0
  %t210 = select i1 %t209, i32 %a1.first.192, i32 %a1.first.186  ; result low (null-left → right's low)
  %t211 = sext i32 %t210 to i64
  %t212 = add i64 %t211, %t208
  %t213 = sub i64 %t212, 1  ; low + total_len - 1
  %t214 = sext i32 %a1.last.194 to i64
  %t215 = select i1 %t209, i64 %t214, i64 %t213  ; result high (null-left → right's high)
  %t216 = icmp ne i64 %t208, 0
  %t218 = sext i32 2147483647 to i64
  %t219 = icmp sgt i64 %t215, %t218
  %t220 = and i1 %t219, %t216  ; upper-bound check (non-null result)
  br i1 %t220, label %L76, label %L77, !prof !0
L76:
  br label %L66  ; catenation result upper bound exceeds index subtype
L77:
  %a.block.bytes.221 = add i64 %t208, 8  ; bounds and elements together
  %a.bounds.222 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.221)
  %a.data.223 = getelementptr i8, ptr %a.bounds.222, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.223, ptr %a.data.189, i64 %t201, i1 false)
  %t224 = getelementptr i8, ptr %a.data.223, i64 %t201
  call void @llvm.memcpy.p0.p0.i64(ptr %t224, ptr %a.data.195, i64 %t207, i1 false)
  %t225 = trunc i64 %t215 to i32
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  store i32 %t210, ptr %a1.first.addr.226
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  store i32 %t225, ptr %a1.last.addr.227
  %fat.data.228 = insertvalue {ptr, ptr} undef, ptr %a.data.223, 0
  %fat.229 = insertvalue {ptr, ptr} %fat.data.228, ptr %a.bounds.222, 1
  call void @sparrow__postgres__migrations__must_s2870316667(ptr %this_s12714, {ptr, ptr} %t178, {ptr, ptr} %fat.229)
  ; [sparrow-postgres-migrations.adb:56:16]
  ; CALL Must
  ; apply Must (procedure)
  %t231 = getelementptr [48 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.232 = insertvalue {ptr, ptr} undef, ptr %t231, 0
  %fat.233 = insertvalue {ptr, ptr} %fat.data.232, ptr @.bnd13, 1
  ; apply Image (function)
  %t234 = load i32, ptr %number_s12719, !range !8
  %t235 = call {ptr, ptr} @sparrow__postgres__migrations__image_s4000210170(i32 %t234)
  %t236 = getelementptr [1 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr @.bnd14, 1
  %a.bounds.239 = extractvalue {ptr, ptr} %fat.233, 1
  %a1.first.addr.240 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.241 = load i32, ptr %a1.first.addr.240
  %a1.last.addr.242 = getelementptr inbounds i32, ptr %a.bounds.239, i32 1
  %a1.last.243 = load i32, ptr %a1.last.addr.242
  %a.data.244 = extractvalue {ptr, ptr} %fat.233, 0
  %a.bounds.245 = extractvalue {ptr, ptr} %t235, 1
  %a1.first.addr.246 = getelementptr inbounds i32, ptr %a.bounds.245, i32 0
  %a1.first.247 = load i32, ptr %a1.first.addr.246
  %a1.last.addr.248 = getelementptr inbounds i32, ptr %a.bounds.245, i32 1
  %a1.last.249 = load i32, ptr %a1.last.addr.248
  %a.data.250 = extractvalue {ptr, ptr} %t235, 0
  %a.bounds.251 = extractvalue {ptr, ptr} %fat.238, 1
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.251, i32 0
  %a1.first.253 = load i32, ptr %a1.first.addr.252
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %a.bounds.251, i32 1
  %a1.last.255 = load i32, ptr %a1.last.addr.254
  %a.data.256 = extractvalue {ptr, ptr} %fat.238, 0
  %t257 = sext i32 %a1.first.241 to i64
  %t258 = sext i32 %a1.last.243 to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t263 = sext i32 %a1.first.247 to i64
  %t264 = sext i32 %a1.last.249 to i64
  %t265 = sub i64 %t264, %t263
  %t266 = add i64 %t265, 1
  %t267 = icmp sgt i64 %t263, %t264
  %t268 = select i1 %t267, i64 0, i64 %t266
  %t269 = add i64 %t262, %t268
  %t270 = sext i32 %a1.first.253 to i64
  %t271 = sext i32 %a1.last.255 to i64
  %t272 = sub i64 %t271, %t270
  %t273 = add i64 %t272, 1
  %t274 = icmp sgt i64 %t270, %t271
  %t275 = select i1 %t274, i64 0, i64 %t273
  %t276 = add i64 %t269, %t275
  %t277 = icmp eq i64 %t262, 0
  %t278 = select i1 %t277, i32 %a1.first.247, i32 %a1.first.241  ; result low (null-left → right's low)
  %t279 = icmp eq i64 %t269, 0
  %t280 = select i1 %t279, i32 %a1.first.253, i32 %t278  ; result low (null-left → right's low)
  %t281 = sext i32 %t280 to i64
  %t282 = add i64 %t281, %t276
  %t283 = sub i64 %t282, 1  ; low + total_len - 1
  %t284 = sext i32 %a1.last.255 to i64
  %t285 = select i1 %t279, i64 %t284, i64 %t283  ; result high (null-left → right's high)
  %t286 = icmp ne i64 %t276, 0
  %t288 = sext i32 2147483647 to i64
  %t289 = icmp sgt i64 %t285, %t288
  %t290 = and i1 %t289, %t286  ; upper-bound check (non-null result)
  br i1 %t290, label %L78, label %L79, !prof !0
L78:
  br label %L66  ; catenation result upper bound exceeds index subtype
L79:
  %a.block.bytes.291 = add i64 %t276, 8  ; bounds and elements together
  %a.bounds.292 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.291)
  %a.data.293 = getelementptr i8, ptr %a.bounds.292, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.293, ptr %a.data.244, i64 %t262, i1 false)
  %t294 = getelementptr i8, ptr %a.data.293, i64 %t262
  call void @llvm.memcpy.p0.p0.i64(ptr %t294, ptr %a.data.250, i64 %t268, i1 false)
  %t295 = add i64 %t262, %t268  ; past operand 2
  %t296 = getelementptr i8, ptr %a.data.293, i64 %t295
  call void @llvm.memcpy.p0.p0.i64(ptr %t296, ptr %a.data.256, i64 %t275, i1 false)
  %t297 = trunc i64 %t285 to i32
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.292, i32 0
  store i32 %t280, ptr %a1.first.addr.298
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.292, i32 1
  store i32 %t297, ptr %a1.last.addr.299
  %fat.data.300 = insertvalue {ptr, ptr} undef, ptr %a.data.293, 0
  %fat.301 = insertvalue {ptr, ptr} %fat.data.300, ptr %a.bounds.292, 1
  %t302 = getelementptr [10 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.303 = insertvalue {ptr, ptr} undef, ptr %t302, 0
  %fat.304 = insertvalue {ptr, ptr} %fat.data.303, ptr @.bnd15, 1
  ; apply Image (function)
  %t305 = load i32, ptr %number_s12719, !range !8
  %t306 = call {ptr, ptr} @sparrow__postgres__migrations__image_s4000210170(i32 %t305)
  %a.bounds.307 = extractvalue {ptr, ptr} %fat.304, 1
  %a1.first.addr.308 = getelementptr inbounds i32, ptr %a.bounds.307, i32 0
  %a1.first.309 = load i32, ptr %a1.first.addr.308
  %a1.last.addr.310 = getelementptr inbounds i32, ptr %a.bounds.307, i32 1
  %a1.last.311 = load i32, ptr %a1.last.addr.310
  %a.data.312 = extractvalue {ptr, ptr} %fat.304, 0
  %a.bounds.313 = extractvalue {ptr, ptr} %t306, 1
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.313, i32 0
  %a1.first.315 = load i32, ptr %a1.first.addr.314
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.313, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %a.data.318 = extractvalue {ptr, ptr} %t306, 0
  %t319 = sext i32 %a1.first.309 to i64
  %t320 = sext i32 %a1.last.311 to i64
  %t321 = sub i64 %t320, %t319
  %t322 = add i64 %t321, 1
  %t323 = icmp sgt i64 %t319, %t320
  %t324 = select i1 %t323, i64 0, i64 %t322
  %t325 = sext i32 %a1.first.315 to i64
  %t326 = sext i32 %a1.last.317 to i64
  %t327 = sub i64 %t326, %t325
  %t328 = add i64 %t327, 1
  %t329 = icmp sgt i64 %t325, %t326
  %t330 = select i1 %t329, i64 0, i64 %t328
  %t331 = add i64 %t324, %t330
  %t332 = icmp eq i64 %t324, 0
  %t333 = select i1 %t332, i32 %a1.first.315, i32 %a1.first.309  ; result low (null-left → right's low)
  %t334 = sext i32 %t333 to i64
  %t335 = add i64 %t334, %t331
  %t336 = sub i64 %t335, 1  ; low + total_len - 1
  %t337 = sext i32 %a1.last.317 to i64
  %t338 = select i1 %t332, i64 %t337, i64 %t336  ; result high (null-left → right's high)
  %t339 = icmp ne i64 %t331, 0
  %t341 = sext i32 2147483647 to i64
  %t342 = icmp sgt i64 %t338, %t341
  %t343 = and i1 %t342, %t339  ; upper-bound check (non-null result)
  br i1 %t343, label %L80, label %L81, !prof !0
L80:
  br label %L66  ; catenation result upper bound exceeds index subtype
L81:
  %a.block.bytes.344 = add i64 %t331, 8  ; bounds and elements together
  %a.bounds.345 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.344)
  %a.data.346 = getelementptr i8, ptr %a.bounds.345, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.346, ptr %a.data.312, i64 %t324, i1 false)
  %t347 = getelementptr i8, ptr %a.data.346, i64 %t324
  call void @llvm.memcpy.p0.p0.i64(ptr %t347, ptr %a.data.318, i64 %t330, i1 false)
  %t348 = trunc i64 %t338 to i32
  %a1.first.addr.349 = getelementptr inbounds i32, ptr %a.bounds.345, i32 0
  store i32 %t333, ptr %a1.first.addr.349
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.345, i32 1
  store i32 %t348, ptr %a1.last.addr.350
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %a.data.346, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr %a.bounds.345, 1
  call void @sparrow__postgres__migrations__must_s2870316667(ptr %this_s12714, {ptr, ptr} %fat.301, {ptr, ptr} %fat.352)
  br label %L73
L75:
  br label %L73
  ; -- END IF
L73:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.167
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.354 = load { ptr, i64, i64 }, ptr %ss.mark.165
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.354)  ; secondary stack master left
  br label %L71
L71:
  %t355 = icmp eq i64 %t163, %Each.last
  br i1 %t355, label %L72, label %L82  ; -> loop.exit / loop.inc
L82:
  %t356 = add nsw i64 %t163, 1
  store i64 %t356, ptr %t145
  br label %L70
L72:
  ; [sparrow-postgres-migrations.adb:61:7]
  ; CALL Must
  ; apply Must (procedure)
  %t358 = getelementptr [6 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.359 = insertvalue {ptr, ptr} undef, ptr %t358, 0
  %fat.360 = insertvalue {ptr, ptr} %fat.data.359, ptr @.bnd16, 1
  %t361 = getelementptr [18 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd17, 1
  call void @sparrow__postgres__migrations__must_s2870316667(ptr %this_s12714, {ptr, ptr} %fat.360, {ptr, ptr} %fat.363)
  %ss.mark.held.364 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.364)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__postgres__migrations___elab() {
entry:
  ; elaborate No_Steps
  %t8 = sext i32 1 to i64
  %t9 = sext i32 0 to i64
  %t10 = sub i64 %t9, %t8
  %t11 = add i64 %t10, 1
  %t12 = icmp sgt i64 %t8, %t9
  %t13 = select i1 %t12, i64 0, i64 %t11
  %t14 = mul i64 %t13, 20  ; * element size
  %t15 = mul i64 %t13, 20  ; * element size
  %t16 = call ptr @__ada_allocate (i64 %t15)
  call void @llvm.memcpy.p0.p0.i64(ptr %t16, ptr @sparrow__migrations__no_steps, i64 %t14, i1 false)
  %t17 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr = getelementptr inbounds i32, ptr %t17, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t17, i32 1
  store i32 0, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t17, 1
  store {ptr, ptr} %fat, ptr @sparrow__postgres__migrations__no_steps
  store i1 true, ptr @sparrow__postgres__migrations__version_s2947844262.elab  ; Version body elaborated
  store i1 true, ptr @sparrow__postgres__migrations__apply_s3422923412.elab  ; Apply body elaborated
  store i1 true, ptr @sparrow__postgres__migrations.elab  ; Migrations body elaborated
  ret void
}


; String constants
@sparrow__postgres__migrations.elab = linkonce_odr global i1 false
@sparrow__postgres__migrations__apply_s3422923412.elab = linkonce_odr global i1 false
@sparrow__postgres__migrations__version_s2947844262.elab = linkonce_odr global i1 false
@sparrow__postgres__migrations__image_s4000210170.elab = linkonce_odr global i1 false
@sparrow__postgres__migrations__must_s2870316667.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [8 x i8] c"ROLLBACK", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__postgres__migrations__scalar_s2741468212.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [70 x i8] c"SELECT coalesce((SELECT max(version) FROM schema_migrations), 0)::text", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 70]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [51 x i8] c" WHERE to_regclass('schema_migrations') IS NOT NULL", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 51]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [36 x i8] c"BEGIN; SELECT pg_advisory_xact_lock(", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c")", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [25 x i8] c"migrations: take the lock", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [44 x i8] c"CREATE TABLE IF NOT EXISTS schema_migrations", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 44]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [73 x i8] c" (version bigint PRIMARY KEY, applied timestamptz NOT NULL DEFAULT now())", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 73]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [36 x i8] c"migrations: create schema_migrations", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [61 x i8] c"SELECT coalesce(max(version), 0)::text FROM schema_migrations", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 61]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [10 x i8] c"migration ", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [48 x i8] c"INSERT INTO schema_migrations (version) VALUES (", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [1 x i8] c")", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [10 x i8] c"migration ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [6 x i8] c"COMMIT", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [18 x i8] c"migrations: commit", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L506, label %L505, !prof !1  ; stack extent probe
L505:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L506
L506:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L508, label %L507, !prof !1
L507:
  br label %L509
L509:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L508:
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
; External Ada subprogram declarations

  ; [sparrow-postgres_wire.ads:13:4]
  ; CONST Null_Length : i32
  ; [sparrow-postgres_wire.ads:15:4]
  ; CONST Max_Buffer_Length : i32

; ============================================================
; FUNCTION Framed
  ; [sparrow-postgres_wire.ads:18:4]
@sparrow__postgres_wire__null_field = linkonce_odr global [8 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Is_Null
  ; [sparrow-postgres_wire.ads:28:4]
; ============================================================
; FUNCTION Inside
  ; [sparrow-postgres_wire.ads:31:4]
; ============================================================
define linkonce_odr i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %data_s12023 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %data_s12023
  %item_s12024 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.ads:32:61]
  ; RETURN from Inside
  %t6 = getelementptr i8, ptr %item_s12024, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Length
  %t8 = add i32 0, 0
  %t9 = icmp sge i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check668
Landthen_check668:
  br i1 %t11, label %Landthen_right666, label %Landthen_done667
Landthen_right666:
  %t13 = getelementptr i8, ptr %item_s12024, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .Position
  %t16 = load {ptr, ptr}, ptr %data_s12023
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t20 = icmp sge i32 %t14, %a1.first
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_merge669
Landthen_merge669:
  br label %Landthen_done667
Landthen_done667:
  %t23 = phi i1 [ false, %Landthen_check668 ], [ %t22, %Landthen_merge669 ]
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_check672
Landthen_check672:
  br i1 %t25, label %Landthen_right670, label %Landthen_done671
Landthen_right670:
  %t27 = getelementptr i8, ptr %item_s12024, i64 4  ; field
  %t28 = load i32, ptr %t27  ; .Length
  %t30 = load {ptr, ptr}, ptr %data_s12023
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = getelementptr i8, ptr %item_s12024, i64 0  ; field
  %t36 = load i32, ptr %t35  ; .Position
  %t38 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L673, label %L674, !prof !0
L673:
  br label %L675
L675:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; arithmetic overflow
  unreachable
L674:
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t39, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L676, label %L677, !prof !0
L676:
  br label %L675  ; arithmetic overflow
L677:
  %t47 = icmp sle i32 %t28, %t45
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge678
Landthen_merge678:
  br label %Landthen_done671
Landthen_done671:
  %t50 = phi i1 [ false, %Landthen_check672 ], [ %t49, %Landthen_merge678 ]
  %t51 = zext i1 %t50 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t51
}


; ============================================================
; FUNCTION Byte
  ; [sparrow-postgres_wire.adb:10:4]
; ============================================================
; FUNCTION Word
  ; [sparrow-postgres_wire.adb:17:4]
; ============================================================
; FUNCTION Short
  ; [sparrow-postgres_wire.adb:25:4]
; ============================================================
; FUNCTION Signed_Word
  ; [sparrow-postgres_wire.adb:32:4]
; ============================================================
; PROCEDURE Next_Column
  ; [sparrow-postgres_wire.adb:39:4]
; ============================================================
; FUNCTION Error_Field
  ; [sparrow-postgres_wire.adb:66:4]
; ============================================================
; FUNCTION Text
  ; [sparrow-postgres_wire.adb:91:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %data_s12058 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L804, label %L803, !prof !1  ; stack extent probe
L803:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L804
L804:
  store {ptr, ptr} %p0, ptr %data_s12058
  %item_s12059 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:92:7]
  ; RETURN from Text
  ; [sparrow-postgres_wire.adb:92:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12058
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12059)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L806, label %L807  ; IF expression condition
L806:
  ; apply Data (symbol)
  %t9 = load {ptr, ptr}, ptr %data_s12058
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = getelementptr i8, ptr %item_s12059, i64 0  ; field
  %t18 = load i32, ptr %t17  ; .Position
  %t20 = getelementptr i8, ptr %item_s12059, i64 0  ; field
  %t21 = load i32, ptr %t20  ; .Position
  %t23 = getelementptr i8, ptr %item_s12059, i64 4  ; field
  %t24 = load i32, ptr %t23  ; .Length
  %t26 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t24)
  %t27 = extractvalue {i32, i1} %t26, 0
  %t28 = extractvalue {i32, i1} %t26, 1
  br i1 %t28, label %L808, label %L809, !prof !0
L808:
  br label %L810
L810:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; arithmetic overflow
  unreachable
L809:
  %t30 = add i32 0, 1
  %t32 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t27, i32 %t30)
  %t33 = extractvalue {i32, i1} %t32, 0
  %t34 = extractvalue {i32, i1} %t32, 1
  br i1 %t34, label %L811, label %L812, !prof !0
L811:
  br label %L810  ; arithmetic overflow
L812:
  %t35 = icmp slt i32 %t18, %a1.first
  %t36 = icmp sgt i32 %t18, %a1.last
  %t37 = or i1 %t35, %t36
  %t38 = icmp slt i32 %t33, %a1.first
  %t39 = or i1 %t37, %t38
  %t40 = icmp sgt i32 %t33, %a1.last
  %t41 = or i1 %t39, %t40
  %t42 = icmp sle i32 %t18, %t33
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L813, label %L814, !prof !0
L813:
  br label %L810  ; slice bound outside array
L814:
  %t44 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t44  ; &A (slice'FIRST)
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.47
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr.48
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L815
L815:
  br label %L805
L807:
  %t51 = getelementptr [0 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd19, 1
  br label %L816
L816:
  br label %L805
L805:
  %t54 = phi {ptr, ptr} [ %fat, %L815 ], [ %fat.53, %L816 ]
  %a.data.55 = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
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
  %t67 = mul i64 %t66, 1
  %a.block.bytes = add i64 %t67, 8  ; bounds and elements together
  %a.bounds.69 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.70 = getelementptr i8, ptr %a.bounds.69, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.69, ptr %a.bounds.56, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.70, ptr %a.data.55, i64 %t67, i1 false)
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %a.data.70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr %a.bounds.69, 1
  ret {ptr, ptr} %fat.72
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-postgres_wire.adb:98:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-postgres_wire.adb:127:4]
; ============================================================
; FUNCTION Float_Value
  ; [sparrow-postgres_wire.adb:136:4]

; ============================================================
; FUNCTION Element_Count
  ; [sparrow-postgres_wire.adb:170:4]
; ============================================================
; FUNCTION Element
  ; [sparrow-postgres_wire.adb:181:4]
; Package body elaboration
define linkonce_odr void @sparrow__postgres_wire___elab() {
entry:
  ; elaborate Null_Field
  %t6 = getelementptr i8, ptr @sparrow__postgres_wire__null_field, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 1
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L955, label %L954, !prof !1
L954:
  br label %L956
L956:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L955:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t19 = icmp sge i32 -1, -1
  %t20 = icmp sle i32 -1, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L958, label %L957, !prof !1
L957:
  br label %L956  ; bound check
L958:
  store i32 -1, ptr %t15
  store i1 true, ptr @sparrow__postgres_wire__word_s4141967080.elab  ; Word body elaborated
  store i1 true, ptr @sparrow__postgres_wire__short_s2920819091.elab  ; Short body elaborated
  store i1 true, ptr @sparrow__postgres_wire__next_column_s2650395296.elab  ; Next_Column body elaborated
  store i1 true, ptr @sparrow__postgres_wire__error_field_s3206232480.elab  ; Error_Field body elaborated
  store i1 true, ptr @sparrow__postgres_wire__text_s2695507899.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__postgres_wire__integer_value_s2901713690.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__boolean_value_s4225302770.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__float_value_s3709857337.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__element_count_s3548818068.elab  ; Element_Count body elaborated
  store i1 true, ptr @sparrow__postgres_wire__element_s3381496700.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__postgres_wire.elab  ; Postgres_Wire body elaborated
  ret void
}


; String constants
@sparrow__postgres_wire.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__word_s4141967080.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__short_s2920819091.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__next_column_s2650395296.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__error_field_s3206232480.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__text_s2695507899.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__integer_value_s2901713690.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__boolean_value_s4225302770.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__float_value_s3709857337.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__element_count_s3548818068.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__element_s3381496700.elab = linkonce_odr global i1 false
@.str19 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims

  ; [turboada-runtime-legacy.ada:90:3]
  ; CONST CHAR_BIT : i32
  ; [turboada-runtime-legacy.ada:91:3]
  ; CONST SCHAR_MIN : i32
  ; [turboada-runtime-legacy.ada:92:3]
  ; CONST SCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:93:3]
  ; CONST UCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:115:3]
  ; CONST nul : i8
@interfaces__c__nul = linkonce_odr global i8 0, align 4

; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:133:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:134:3]
; ============================================================
; FUNCTION Is_Nul_Terminated
  ; [turboada-runtime-legacy.ada:137:3]
; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:146:3]
; ============================================================
; FUNCTION Text_Length
  ; [turboada-runtime-legacy.ada:171:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:183:3]
; ============================================================
; PROCEDURE To_C
  ; [turboada-runtime-legacy.ada:191:3]
; ============================================================
; PROCEDURE To_Ada
  ; [turboada-runtime-legacy.ada:208:3]
; Package body elaboration
define linkonce_odr void @interfaces__c___elab() nounwind uwtable {
entry:
  ; elaborate nul
  %t5 = add i8 0, 0  ; First'FIRST
  store i8 %t5, ptr @interfaces__c__nul
  store i1 true, ptr @interfaces__c__to_c_s3694076133.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s3380838621.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__is_nul_terminated_s3399445180.elab  ; Is_Nul_Terminated body elaborated
  store i1 true, ptr @interfaces__c__to_c_s4199585234.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2966292888.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__to_c_s2947667258.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2233878263.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c.elab  ; C body elaborated
  ret void
}


; String constants
@interfaces__c.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s3694076133.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s3380838621.elab = linkonce_odr global i1 false
@interfaces__c__is_nul_terminated_s3399445180.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s4199585234.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2966292888.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s2947667258.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2233878263.elab = linkonce_odr global i1 false
declare void @sparrow__os__write_error_s2428157781({ptr, ptr})
declare void @sparrow__os__quit_s2701081346(i32)
@sparrow__os__no_file = external global ptr
@sparrow__postgres__no_parameters = linkonce_odr global ptr null, align 4

; ============================================================
; FUNCTION Define
  ; [sparrow-postgres.ads:76:4]
@sparrow__postgres__no_state = linkonce_odr global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:89:4]
  ; CONST Unique_Violation : ptr
@sparrow__postgres__unique_violation = linkonce_odr global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:90:4]
  ; CONST Foreign_Key_Violation : ptr
@sparrow__postgres__foreign_key_violation = linkonce_odr global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:91:4]
  ; CONST Not_Null_Violation : ptr
@sparrow__postgres__not_null_violation = linkonce_odr global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:92:4]
  ; CONST Check_Violation : ptr
@sparrow__postgres__check_violation = linkonce_odr global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:93:4]
  ; CONST Serialization_Failure : ptr
@sparrow__postgres__serialization_failure = linkonce_odr global [5 x i8] zeroinitializer, align 4

; ============================================================
; FUNCTION Is_Null
  ; [sparrow-postgres.ads:229:4]
; ============================================================
; FUNCTION Valid
  ; [sparrow-postgres.ads:255:4]
; ============================================================
; FUNCTION Is_Connected
  ; [sparrow-postgres.ads:263:4]
@sparrow__postgres__execute_command = linkonce_odr global i8 0, align 2
  ; [sparrow-postgres.adb:25:4]
  ; CONST Sync_Command : i8
@sparrow__postgres__sync_command = linkonce_odr global i8 0, align 2
  ; [sparrow-postgres.adb:86:4]
  ; CONST CONNECTION_OK : i32
  ; [sparrow-postgres.adb:87:4]
  ; CONST PGRES_EMPTY_QUERY : i32
  ; [sparrow-postgres.adb:88:4]
  ; CONST PGRES_COMMAND_OK : i32
  ; [sparrow-postgres.adb:89:4]
  ; CONST PGRES_TUPLES_OK : i32
  ; [sparrow-postgres.adb:90:4]
  ; CONST PGRES_FATAL_ERROR : i32
  ; [sparrow-postgres.adb:91:4]
  ; CONST PGRES_PIPELINE_SYNC : i32
  ; [sparrow-postgres.adb:92:4]
  ; CONST PG_DIAG_SQLSTATE : i32
  ; [sparrow-postgres.adb:93:4]
  ; CONST PG_DIAG_MESSAGE : i32
  ; [sparrow-postgres.adb:94:4]
  ; CONST Binary_Format : i32

; ============================================================
; FUNCTION To_Ada
  ; [sparrow-postgres.adb:97:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %p0) inlinehint {
entry:
  %item_s12426 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1213, label %L1212, !prof !1  ; stack extent probe
L1212:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1213
L1213:
  store i64 %p0, ptr %item_s12426
  ; [sparrow-postgres.adb:97:66]
  ; RETURN from To_Ada
  ; apply From_C (function)
  %t5 = load i64, ptr %item_s12426
  %t6 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t5)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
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
  %t19 = mul i64 %t18, 1
  %a.block.bytes = add i64 %t19, 8  ; bounds and elements together
  %a.bounds.21 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.22 = getelementptr i8, ptr %a.bounds.21, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.21, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.22, ptr %a.data, i64 %t19, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.21, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Clip
  ; [sparrow-postgres.adb:101:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12428 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12428
  ; [sparrow-postgres.adb:102:7]
  ; RETURN from Clip
  ; [sparrow-postgres.adb:102:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %text_s12428
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = sext i32 %a1.first to i64
  %t13 = sext i32 %a1.last to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t18 = add i32 0, 512
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sle i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L1217, label %L1218  ; IF expression condition
L1217:
  %t23 = load {ptr, ptr}, ptr %text_s12428
  br label %L1219
L1219:
  br label %L1216
L1218:
  %t24 = getelementptr [3 x i8], ptr @.str20, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  ; apply Text (symbol)
  %t27 = load {ptr, ptr}, ptr %text_s12428
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t35 = load {ptr, ptr}, ptr %text_s12428
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = add i32 0, 508
  %t41 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.38, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L1220, label %L1221, !prof !0
L1220:
  br label %L1222
L1222:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; arithmetic overflow
  unreachable
L1221:
  %t46 = load {ptr, ptr}, ptr %text_s12428
  %a.bounds.47 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp slt i32 %t42, %a1.first.31
  %t51 = icmp sgt i32 %t42, %a1.last.33
  %t52 = or i1 %t50, %t51
  %t53 = icmp slt i32 %a1.last.49, %a1.first.31
  %t54 = or i1 %t52, %t53
  %t55 = icmp sgt i32 %a1.last.49, %a1.last.33
  %t56 = or i1 %t54, %t55
  %t57 = icmp sle i32 %t42, %a1.last.49
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L1223, label %L1224, !prof !0
L1223:
  br label %L1222  ; slice bound outside array
L1224:
  %t59 = sub i32 %t42, %a1.first.31
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t59  ; &A (slice'FIRST)
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t42, ptr %a1.first.addr.62
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.49, ptr %a1.last.addr.63
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.slot, 1
  %a.bounds.66 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %a.data.71 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.65, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %a.data.77 = extractvalue {ptr, ptr} %fat.65, 0
  %t78 = sext i32 %a1.first.68 to i64
  %t79 = sext i32 %a1.last.70 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = sext i32 %a1.first.74 to i64
  %t85 = sext i32 %a1.last.76 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t90 = add i64 %t83, %t89
  %t91 = icmp eq i64 %t83, 0
  %t92 = select i1 %t91, i32 %a1.first.74, i32 %a1.first.68  ; result low (null-left → right's low)
  %t93 = sext i32 %t92 to i64
  %t94 = add i64 %t93, %t90
  %t95 = sub i64 %t94, 1  ; low + total_len - 1
  %t96 = sext i32 %a1.last.76 to i64
  %t97 = select i1 %t91, i64 %t96, i64 %t95  ; result high (null-left → right's high)
  %t98 = icmp ne i64 %t90, 0
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sgt i64 %t97, %t100
  %t102 = and i1 %t101, %t98  ; upper-bound check (non-null result)
  br i1 %t102, label %L1225, label %L1226, !prof !0
L1225:
  br label %L1222  ; catenation result upper bound exceeds index subtype
L1226:
  %a.block.bytes = add i64 %t90, 8  ; bounds and elements together
  %a.bounds.104 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.105 = getelementptr i8, ptr %a.bounds.104, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.105, ptr %a.data.71, i64 %t83, i1 false)
  %t106 = getelementptr i8, ptr %a.data.105, i64 %t83
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.77, i64 %t89, i1 false)
  %t107 = trunc i64 %t97 to i32
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  store i32 %t92, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  store i32 %t107, ptr %a1.last.addr.109
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %a.data.105, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.104, 1
  br label %L1227
L1227:
  br label %L1216
L1216:
  %t112 = phi {ptr, ptr} [ %t23, %L1219 ], [ %fat.111, %L1227 ]
  %a.data.113 = extractvalue {ptr, ptr} %t112, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t119 = sext i32 %a1.first.116 to i64
  %t120 = sext i32 %a1.last.118 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = mul i64 %t124, 1
  %a.block.bytes.126 = add i64 %t125, 8  ; bounds and elements together
  %a.bounds.127 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.126)
  %a.data.128 = getelementptr i8, ptr %a.bounds.127, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.127, ptr %a.bounds.114, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.128, ptr %a.data.113, i64 %t125, i1 false)
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %a.data.128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr %a.bounds.127, 1
  ret {ptr, ptr} %fat.130
}


; ============================================================
; FUNCTION Trimmed
  ; [sparrow-postgres.adb:105:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12430 = alloca {ptr, ptr}
  %last_s12431 = alloca i32
  %t43 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12430
  ; [sparrow-postgres.adb:106:7]
  ; VAR Last : i32
  %t6 = load {ptr, ptr}, ptr %text_s12430
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12431
  ; [sparrow-postgres.adb:108:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1230
  ; -- loop header (L1230)
L1230:
  ; -- WHILE condition
  %t11 = load i32, ptr %last_s12431, !range !7
  %t13 = load {ptr, ptr}, ptr %text_s12430
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t17 = icmp sge i32 %t11, %a1.first
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check1235
Landthen_check1235:
  br i1 %t19, label %Landthen_right1233, label %Landthen_done1234
Landthen_right1233:
  ; apply Text (symbol)
  %t20 = load {ptr, ptr}, ptr %text_s12430
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds.22 = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = load i32, ptr %last_s12431, !range !7
  %a.last = sext i32 %t27 to i64
  %t29 = sext i32 %a1.first.24 to i64
  %t30 = sext i32 %a1.last.26 to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1236, label %L1237, !prof !0
L1236:
  br label %L1238
L1238:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; index check failed
  unreachable
L1237:
  %t38 = sext i32 %t27 to i64
  %t39 = sext i32 %a1.first.24 to i64
  %elt.offset = sub nsw i64 %t38, %t39  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t43
  %t45 = icmp eq i8 %a.elt, 10
  %t46 = xor i1 %t45, 1
  %t47 = load i1, ptr %t43
  %t48 = and i1 %t47, %t46
  store i1 %t48, ptr %t43
  %t49 = load i1, ptr %t43
  br i1 %t49, label %L1240, label %L1239  ; try the next choice while none has matched
L1240:
  %t51 = icmp eq i8 %a.elt, 13
  %t52 = xor i1 %t51, 1
  %t53 = load i1, ptr %t43
  %t54 = and i1 %t53, %t52
  store i1 %t54, ptr %t43
  %t55 = load i1, ptr %t43
  br i1 %t55, label %L1241, label %L1239  ; try the next choice while none has matched
L1241:
  %t56 = add i8 0, 32
  %t57 = icmp eq i8 %a.elt, %t56
  %t58 = xor i1 %t57, 1
  %t59 = load i1, ptr %t43
  %t60 = and i1 %t59, %t58
  store i1 %t60, ptr %t43
  br label %L1239
L1239:
  %t61 = load i1, ptr %t43
  %t62 = xor i1 %t61, 1
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Landthen_merge1242
Landthen_merge1242:
  br label %Landthen_done1234
Landthen_done1234:
  %t65 = phi i1 [ false, %Landthen_check1235 ], [ %t64, %Landthen_merge1242 ]
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L1231, label %L1232  ; WHILE cond -> body/exit
  ; -- loop body (L1231)
L1231:
  ; [sparrow-postgres.adb:109:10]
  ; ASSIGN Last :=
  %t68 = load i32, ptr %last_s12431, !range !7
  %t69 = add i32 0, 1
  %t71 = sub nsw i32 %t68, %t69  ; wrapping here is erroneous or impossible
  %t75 = icmp sge i32 %t71, 0
  %t76 = icmp sle i32 %t71, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L1244, label %L1243, !prof !1
L1243:
  br label %L1238  ; bound check
L1244:
  store i32 %t71, ptr %last_s12431  ; assignment
  ; -- back to loop header
  br label %L1230
  ; -- END LOOP (L1232)
L1232:
  ; [sparrow-postgres.adb:111:7]
  ; RETURN from Trimmed
  ; apply Text (symbol)
  %t78 = load {ptr, ptr}, ptr %text_s12430
  %a.data.79 = extractvalue {ptr, ptr} %t78, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %t78, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t86 = load {ptr, ptr}, ptr %text_s12430
  %a.bounds.87 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %t90 = load i32, ptr %last_s12431, !range !7
  %t91 = icmp slt i32 %a1.first.89, %a1.first.82
  %t92 = icmp sgt i32 %a1.first.89, %a1.last.84
  %t93 = or i1 %t91, %t92
  %t94 = icmp slt i32 %t90, %a1.first.82
  %t95 = or i1 %t93, %t94
  %t96 = icmp sgt i32 %t90, %a1.last.84
  %t97 = or i1 %t95, %t96
  %t98 = icmp sle i32 %a1.first.89, %t90
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L1245, label %L1246, !prof !0
L1245:
  br label %L1238  ; slice bound outside array
L1246:
  %t100 = sub i32 %a1.first.89, %a1.first.82
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.79, i32 %t100  ; &A (slice'FIRST)
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.89, ptr %a1.first.addr.103
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t90, ptr %a1.last.addr.104
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.107 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = sext i32 %a1.first.110 to i64
  %t114 = sext i32 %a1.last.112 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = mul i64 %t118, 1
  %a.block.bytes = add i64 %t119, 8  ; bounds and elements together
  %a.bounds.121 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.122 = getelementptr i8, ptr %a.bounds.121, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.121, ptr %a.bounds.108, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.122, ptr %a.data.107, i64 %t119, i1 false)
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %a.data.122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr %a.bounds.121, 1
  ret {ptr, ptr} %fat.124
}


; ============================================================
; PROCEDURE Remember
  ; [sparrow-postgres.adb:114:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__remember_s2398935535(ptr nonnull noalias nocapture dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12434 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %kept_s12435 = alloca {ptr, ptr}
  %this_s12433 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12434
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:115:7]
  ; CONST Kept : {ptr, ptr}
  ; apply Clip (function)
  ; apply Trimmed (function)
  %t7 = load {ptr, ptr}, ptr %message_s12434
  %t8 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t7)
  %t9 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %t8)
  store {ptr, ptr} %t9, ptr %kept_s12435  ; the object IS the result
  ; [sparrow-postgres.adb:117:7]
  ; ASSIGN indexed/slice :=
  %t11 = getelementptr i8, ptr %this_s12433, i64 106  ; field
  %t12 = add i32 0, 1
  %t14 = load {ptr, ptr}, ptr %kept_s12435
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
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
  %t26 = sext i32 %t12 to i64
  %t29 = icmp slt i64 %t26, 1
  %t30 = icmp sgt i64 %t26, 512
  %t31 = or i1 %t29, %t30
  %t32 = icmp slt i64 %t25, 1
  %t33 = or i1 %t31, %t32
  %t34 = icmp sgt i64 %t25, 512
  %t35 = or i1 %t33, %t34
  %t36 = icmp sle i64 %t26, %t25
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L1249, label %L1250, !prof !0
L1249:
  br label %L1251
L1251:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; slice bound outside array
  unreachable
L1250:
  %t39 = sub i64 %t26, 1  ; slice start - array low
  %t40 = sext i64 %t26 to i128
  %t41 = sext i64 %t25 to i128
  %t42 = sub i128 %t41, %t40
  %t43 = add i128 %t42, 1
  %t44 = icmp sgt i128 %t40, %t41
  %t45 = select i1 %t44, i128 0, i128 %t43
  %t46 = trunc i128 %t45 to i64
  %t47 = load {ptr, ptr}, ptr %kept_s12435
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.51 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  %t56 = sext i32 %a1.first.53 to i64
  %t57 = sext i32 %a1.last.55 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = icmp ne i64 %t61, %t46
  br i1 %t62, label %L1252, label %L1253, !prof !0
L1252:
  br label %L1251  ; length check failed
L1253:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t11, i64 %t39  ; &A (component)
  %a.elt.addr.64 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.64, i64 %t46, i1 false)
  ; [sparrow-postgres.adb:118:7]
  ; ASSIGN .Reason_Length :=
  %t66 = getelementptr i8, ptr %this_s12433, i64 618  ; field
  %t68 = load {ptr, ptr}, ptr %kept_s12435
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = sext i32 %a1.first.71 to i64
  %t75 = sext i32 %a1.last.73 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t82 = sext i32 0 to i64
  %t83 = sext i32 512 to i64
  %t84 = icmp sge i64 %t79, %t82
  %t85 = icmp sle i64 %t79, %t83
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L1255, label %L1254, !prof !1
L1254:
  br label %L1251  ; bound check
L1255:
  %t87 = trunc i64 %t79 to i32
  store i32 %t87, ptr %t66  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-postgres.adb:122:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__fail_s2398935535(ptr nonnull noalias nocapture dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12438 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1257, label %L1256, !prof !1  ; stack extent probe
L1256:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1257
L1257:
  %this_s12437 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12438
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:124:7]
  ; CALL Remember
  ; apply Remember (procedure)
  %t8 = load {ptr, ptr}, ptr %message_s12438
  call void @sparrow__postgres__remember_s2398935535(ptr %this_s12437, {ptr, ptr} %t8)
  ; [sparrow-postgres.adb:125:7]
  ; RAISE sparrow__postgres__connection_error
  ; apply To_String (function)
  ; apply Clip (function)
  ; apply Trimmed (function)
  %t9 = load {ptr, ptr}, ptr %message_s12438
  %t10 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t9)
  %t11 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %t10)
  %t12 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t11)
  call void @__ada_pend_message({ptr, ptr} %t12)
  %t13 = ptrtoint ptr @__exc.sparrow__postgres__connection_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Fail_From_Library
  ; [sparrow-postgres.adb:129:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__fail_from_library_s2398935535(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %what_s12441 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1259, label %L1258, !prof !1  ; stack extent probe
L1258:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1259
L1259:
  %this_s12440 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %what_s12441
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:130:7]
  ; CALL Fail
  ; apply Fail (procedure)
  %t8 = load {ptr, ptr}, ptr %what_s12441
  %t9 = getelementptr [2 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd21, 1
  ; apply Trimmed (function)
  ; apply To_Ada (function)
  ; apply PQerrorMessage (function)
  %t13 = getelementptr i8, ptr %this_s12440, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i64 @sparrow__postgres__pqerrormessage_s2657558939(i64 %t14)
  %t16 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t15)
  %t17 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t16)
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %t17, 0
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = sext i32 %a1.first.26 to i64
  %t43 = sext i32 %a1.last.28 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = add i64 %t41, %t47
  %t49 = sext i32 %a1.first.32 to i64
  %t50 = sext i32 %a1.last.34 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = icmp eq i64 %t41, 0
  %t57 = select i1 %t56, i32 %a1.first.26, i32 %a1.first  ; result low (null-left → right's low)
  %t58 = icmp eq i64 %t48, 0
  %t59 = select i1 %t58, i32 %a1.first.32, i32 %t57  ; result low (null-left → right's low)
  %t60 = sext i32 %t59 to i64
  %t61 = add i64 %t60, %t55
  %t62 = sub i64 %t61, 1  ; low + total_len - 1
  %t63 = sext i32 %a1.last.34 to i64
  %t64 = select i1 %t58, i64 %t63, i64 %t62  ; result high (null-left → right's high)
  %t65 = icmp ne i64 %t55, 0
  %t67 = sext i32 2147483647 to i64
  %t68 = icmp sgt i64 %t64, %t67
  %t69 = and i1 %t68, %t65  ; upper-bound check (non-null result)
  br i1 %t69, label %L1260, label %L1261, !prof !0
L1260:
  br label %L1262
L1262:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t70)  ; catenation result upper bound exceeds index subtype
  unreachable
L1261:
  %a.block.bytes = add i64 %t55, 8  ; bounds and elements together
  %a.bounds.72 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.73 = getelementptr i8, ptr %a.bounds.72, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.73, ptr %a.data, i64 %t41, i1 false)
  %t74 = getelementptr i8, ptr %a.data.73, i64 %t41
  call void @llvm.memcpy.p0.p0.i64(ptr %t74, ptr %a.data.29, i64 %t47, i1 false)
  %t75 = add i64 %t41, %t47  ; past operand 2
  %t76 = getelementptr i8, ptr %a.data.73, i64 %t75
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data.35, i64 %t54, i1 false)
  %t77 = trunc i64 %t64 to i32
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  store i32 %t59, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  store i32 %t77, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %a.data.73, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.72, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12440, {ptr, ptr} %fat.81)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Has_Nul
  ; [sparrow-postgres.adb:133:4]
; ============================================================
define linkonce_odr i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12443 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12721 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12443
  ; [sparrow-postgres.adb:133:53]
  ; RETURN from Has_Nul
  ; [sparrow-postgres.adb:133:53]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t6
  ; [sparrow-postgres.adb:133:53]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12443
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %Symbol.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t20, 0
  br i1 %Symbol.none, label %L1270, label %L1267, !prof !5  ; -> loop.exit / loop.init
L1267:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1268
L1268:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12721  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12721  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L1272, label %L1271  ; the predicate decides / the domain goes on
L1272:
  br label %L1266
L1271:
  br label %L1269
L1269:
  %t33 = icmp eq i64 %t25, %Symbol.last
  br i1 %t33, label %L1270, label %L1273  ; -> loop.exit / loop.inc
L1273:
  %t34 = add nsw i64 %t25, 1
  store i64 %t34, ptr %t7
  br label %L1268
L1270:
  br label %L1265
  ; -- the predicate decided the value before the domain ran out
L1266:
  store i8 1, ptr %t6
  br label %L1265
L1265:
  %t35 = load i8, ptr %t6
  ret i8 %t35
}


; ============================================================
; FUNCTION Wants_System_Roots
  ; [sparrow-postgres.adb:154:4]
; ============================================================
; PROCEDURE Connect
  ; [sparrow-postgres.adb:181:4]
; ============================================================
; PROCEDURE Disconnect
  ; [sparrow-postgres.adb:220:4]
; ============================================================
; PROCEDURE Require_Connection
  ; [sparrow-postgres.adb:238:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__require_connection_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1392, label %L1391, !prof !1  ; stack extent probe
L1391:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1392
L1392:
  %this_s12478 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:239:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12478, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp eq i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1394, label %L1395  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1394:
  ; [sparrow-postgres.adb:240:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t13 = getelementptr [13 x i8], ptr @.str37, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd47, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12478, {ptr, ptr} %fat)
  br label %L1393
L1395:
  br label %L1393
  ; -- END IF
L1393:
  ret void
}


; ============================================================
; FUNCTION Affected
  ; [sparrow-postgres.adb:245:4]
; ============================================================
define linkonce_odr i32 @sparrow__postgres__affected_s3478564698(i64 %p0) {
entry:
  %result_s12480 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s12481 = alloca {ptr, ptr}
  %value_s12482 = alloca i64
  %valid_s12483 = alloca i8, align 4
  %t12 = alloca i64  ; copy-in/copy-out temp
  %t15 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1397, label %L1396, !prof !1  ; stack extent probe
L1396:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1397
L1397:
  store i64 %p0, ptr %result_s12480
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:246:7]
  ; CONST Text : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQcmdTuples (function)
  %t7 = load i64, ptr %result_s12480
  %t8 = call i64 @sparrow__postgres__pqcmdtuples_s2657558939(i64 %t7)
  %t9 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t8)
  store {ptr, ptr} %t9, ptr %text_s12481  ; the object IS the result
  ; [sparrow-postgres.adb:247:7]
  ; VAR Value : i64
  ; [sparrow-postgres.adb:248:7]
  ; VAR Valid : i8
  ; [sparrow-postgres.adb:250:7]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  %t10 = load {ptr, ptr}, ptr %text_s12481
  %t13 = load i64, ptr %value_s12482
  store i64 %t13, ptr %t12  ; copy-in
  %t16 = load i8, ptr %valid_s12483
  store i8 %t16, ptr %t15  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t10, ptr %t12, ptr %t15)
  %t17 = load i64, ptr %t12  ; copy-out
  store i64 %t17, ptr %value_s12482  ; OUT param copy-back
  %t18 = load i8, ptr %t15  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 1
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L1399, label %L1398, !prof !1
L1398:
  br label %L1400
L1400:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; bound check
  unreachable
L1399:
  store i8 %t18, ptr %valid_s12483  ; OUT param copy-back
  ; [sparrow-postgres.adb:251:7]
  ; RETURN from Affected
  ; [sparrow-postgres.adb:251:15]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t26 = load i8, ptr %valid_s12483
  %t28 = icmp ne i8 %t26, 0
  %t29 = xor i1 %t28, 1
  %t27 = zext i1 %t29 to i8
  %t30 = icmp ne i8 %t27, 0
  br label %Lorelse_check1404
Lorelse_check1404:
  br i1 %t30, label %Lorelse_done1403, label %Lorelse_right1402
Lorelse_right1402:
  %t31 = load i64, ptr %value_s12482
  %t32 = add i32 0, 0
  %t34 = sext i32 %t32 to i64
  %t33 = icmp slt i64 %t31, %t34
  %t35 = zext i1 %t33 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Lorelse_merge1405
Lorelse_merge1405:
  br label %Lorelse_done1403
Lorelse_done1403:
  %t37 = phi i1 [ true, %Lorelse_check1404 ], [ %t36, %Lorelse_merge1405 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L1406, label %L1407  ; IF expression condition
L1406:
  %t40 = add i32 0, 0
  br label %L1408
L1408:
  br label %L1401
L1407:
  ; -- condition of arm #2
  %t41 = load i64, ptr %value_s12482
  ; apply Long (type conversion)
  %t42 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t43 = sext i32 %t42 to i64
  %t44 = icmp sgt i64 %t41, %t43
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L1409, label %L1410  ; IF expression condition
L1409:
  %t47 = add i32 0, 2147483647  ; Last'LAST
  br label %L1411
L1411:
  br label %L1401
L1410:
  ; apply NATURAL (type conversion)
  %t48 = load i64, ptr %value_s12482
  %t51 = sext i32 0 to i64
  %t52 = sext i32 2147483647 to i64
  %t53 = icmp sge i64 %t48, %t51
  %t54 = icmp sle i64 %t48, %t52
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L1413, label %L1412, !prof !1
L1412:
  br label %L1400  ; bound check
L1413:
  %t56 = trunc i64 %t48 to i32
  br label %L1414
L1414:
  br label %L1401
L1401:
  %t57 = phi i32 [ %t40, %L1408 ], [ %t47, %L1411 ], [ %t56, %L1414 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t57
}


; ============================================================
; PROCEDURE Describe
  ; [sparrow-postgres.adb:257:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__describe_s2252769884(ptr nonnull noalias nocapture dereferenceable(643) %p0, i64 %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %result_s12486 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %status_s12488 = alloca i32
  %t12 = alloca i1  ; membership choices
  %ss.mark.41 = alloca { ptr, i64, i64 }
  %state_s12489 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1416, label %L1415, !prof !1  ; stack extent probe
L1415:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1416
L1416:
  %this_s12485 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %result_s12486
  %into_s12487 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:258:7]
  ; CONST Status : i32
  ; apply PQresultStatus (function)
  %t7 = load i64, ptr %result_s12486
  %t8 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t7)
  ; bound check omitted: the operands confine the value to int
  store i32 %t8, ptr %status_s12488
  ; [sparrow-postgres.adb:260:7]
  ; ASSIGN .Succeeded :=
  %t10 = getelementptr i8, ptr %into_s12487, i64 0  ; field
  %t11 = load i32, ptr %status_s12488
  store i1 true, ptr %t12
  %t14 = icmp eq i32 %t11, 0
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t12
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t12
  %t18 = load i1, ptr %t12
  br i1 %t18, label %L1418, label %L1417  ; try the next choice while none has matched
L1418:
  %t20 = icmp eq i32 %t11, 1
  %t21 = xor i1 %t20, 1
  %t22 = load i1, ptr %t12
  %t23 = and i1 %t22, %t21
  store i1 %t23, ptr %t12
  %t24 = load i1, ptr %t12
  br i1 %t24, label %L1419, label %L1417  ; try the next choice while none has matched
L1419:
  %t26 = icmp eq i32 %t11, 2
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t12
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t12
  br label %L1417
L1417:
  %t30 = load i1, ptr %t12
  %t31 = xor i1 %t30, 1
  %t32 = zext i1 %t31 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t32, ptr %t10  ; assignment
  ; [sparrow-postgres.adb:261:7]
  ; IF statement
  ; -- evaluate condition
  %t34 = getelementptr i8, ptr %into_s12487, i64 0  ; field
  %t35 = load i8, ptr %t34  ; .Succeeded
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L1421, label %L1422  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1421:
  ; [sparrow-postgres.adb:262:10]
  ; ASSIGN .Affected_Rows :=
  %t38 = getelementptr i8, ptr %into_s12487, i64 18  ; field
  ; apply Affected (function)
  %t39 = load i64, ptr %result_s12486
  %t40 = call i32 @sparrow__postgres__affected_s3478564698(i64 %t39)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t40, ptr %t38  ; assignment
  br label %L1420
L1422:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:264:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.42 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.42, ptr %ss.mark.41
  ; [sparrow-postgres.adb:265:13]
  ; CONST State : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQresultErrorField (function)
  %t43 = load i64, ptr %result_s12486
  %t45 = call i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %t43, i32 67)
  %t46 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t45)
  store {ptr, ptr} %t46, ptr %state_s12489  ; the object IS the result
  ; [sparrow-postgres.adb:267:13]
  ; IF statement
  ; -- evaluate condition
  %t48 = load {ptr, ptr}, ptr %state_s12489
  %a.bounds = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 0, 5  ; 'LENGTH (1)
  %t61 = icmp eq i64 %t59, %t60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L1424, label %L1425  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1424:
  ; [sparrow-postgres.adb:268:16]
  ; ASSIGN .State :=
  %t65 = getelementptr i8, ptr %into_s12487, i64 1  ; field
  %t66 = load {ptr, ptr}, ptr %state_s12489
  %a.data = extractvalue {ptr, ptr} %t66, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t65, ptr %a.data, i64 5, i1 false)
  br label %L1423
L1425:
  br label %L1423
  ; -- END IF
L1423:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.41
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-postgres.adb:271:10]
  ; IF statement
  ; -- evaluate condition
  %t70 = load i32, ptr %status_s12488
  %t72 = icmp eq i32 %t70, 7
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L1427, label %L1428  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1427:
  ; [sparrow-postgres.adb:272:13]
  ; CALL Remember
  ; apply Remember (procedure)
  ; apply To_Ada (function)
  ; apply PQresultErrorField (function)
  %t76 = load i64, ptr %result_s12486
  %t78 = call i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %t76, i32 77)
  %t79 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t78)
  call void @sparrow__postgres__remember_s2398935535(ptr %this_s12485, {ptr, ptr} %t79)
  br label %L1426
L1428:
  br label %L1426
  ; -- END IF
L1426:
  br label %L1420
  ; -- END IF
L1420:
  %ss.mark.held.80 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.80)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Check_Prepared
  ; [sparrow-postgres.adb:278:4]
; ============================================================
; PROCEDURE Prepare
  ; [sparrow-postgres.adb:291:4]
; ============================================================
; FUNCTION Described_Types
  ; [sparrow-postgres.adb:337:4]
; ============================================================
; FUNCTION Word (nested)
  ; [sparrow-postgres.adb:341:7]
; ============================================================
; PROCEDURE Prepare
  ; [sparrow-postgres.adb:372:4]
; ============================================================
; PROCEDURE Run_Script
  ; [sparrow-postgres.adb:382:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__run_script_s4263024952(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %sql_s12524 = alloca {ptr, ptr}
  %text_s12526 = alloca {ptr, ptr}
  %t13 = alloca i8
  %answer_s12527 = alloca i64
  %t63 = alloca [27 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1614, label %L1613, !prof !1  ; stack extent probe
L1613:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1614
L1614:
  %this_s12523 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12524
  %result_s12525 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:383:7]
  ; CONST Text : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %sql_s12524
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t5, 0
  store i8 0, ptr %t13
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd60, 1
  %a.bounds.16 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %a.data.21 = extractvalue {ptr, ptr} %fat, 0
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 %a1.first.18 to i64
  %t29 = sext i32 %a1.last.20 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = add i64 %t27, %t33
  %t35 = icmp eq i64 %t27, 0
  %t36 = select i1 %t35, i32 %a1.first.18, i32 %a1.first  ; result low (null-left → right's low)
  %t37 = sext i32 %t36 to i64
  %t38 = add i64 %t37, %t34
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = sext i32 %a1.last.20 to i64
  %t41 = select i1 %t35, i64 %t40, i64 %t39  ; result high (null-left → right's high)
  %t42 = icmp ne i64 %t34, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L1615, label %L1616, !prof !0
L1615:
  br label %L1617
L1617:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L1616:
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %stack.now.49 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.50 = ptrtoint ptr %stack.now.49 to i64
  %frame.reaches = sub i64 %stack.now.addr.50, %a.block.bytes  ; where this frame reaches
  %stack.floor.52 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.53 = icmp ugt i64 %frame.reaches, %stack.floor.52
  br i1 %stack.fits.53, label %L1619, label %L1618, !prof !1  ; stack extent probe
L1618:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L1619
L1619:
  %t54 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t54)
  %a.data.55 = getelementptr i8, ptr %t54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t27, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t27
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.21, i64 %t33, i1 false)
  %t57 = trunc i64 %t41 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %t54, i32 0
  store i32 %t36, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %t54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr %t54, 1
  store {ptr, ptr} %fat.61, ptr %text_s12526  ; the object IS the result
  ; [sparrow-postgres.adb:384:7]
  ; VAR Answer : i64
  ; [sparrow-postgres.adb:386:7]
  ; ASSIGN Result :=
  %t64 = getelementptr i8, ptr %t63, i64 0  ; field
  store i8 0, ptr %t64
  %t66 = getelementptr i8, ptr %t63, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr @sparrow__postgres__no_state, i64 5, i1 false)
  %t68 = getelementptr i8, ptr %t63, i64 6  ; field
  %t69 = add i32 0, 1
  %t72 = icmp sge i32 %t69, 1
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L1621, label %L1620, !prof !1
L1620:
  br label %L1617  ; bound check
L1621:
  store i32 %t69, ptr %t68
  %t75 = getelementptr i8, ptr %t63, i64 10  ; field
  %t76 = add i32 0, 0
  %t79 = icmp sge i32 %t76, 0
  %t80 = icmp sle i32 %t76, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L1623, label %L1622, !prof !1
L1622:
  br label %L1617  ; bound check
L1623:
  store i32 %t76, ptr %t75
  %t82 = getelementptr i8, ptr %t63, i64 14  ; field
  %t83 = add i32 0, 0
  %t86 = icmp sge i32 %t83, 0
  %t87 = icmp sle i32 %t83, 2147483647
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L1625, label %L1624, !prof !1
L1624:
  br label %L1617  ; bound check
L1625:
  store i32 %t83, ptr %t82
  %t89 = getelementptr i8, ptr %t63, i64 18  ; field
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L1627, label %L1626, !prof !1
L1626:
  br label %L1617  ; bound check
L1627:
  store i32 %t90, ptr %t89
  %t96 = getelementptr i8, ptr %t63, i64 22  ; field
  %t97 = add i32 0, 0
  %t100 = icmp sge i32 %t97, 0
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L1629, label %L1628, !prof !1
L1628:
  br label %L1617  ; bound check
L1629:
  store i32 %t97, ptr %t96
  %t103 = getelementptr i8, ptr %t63, i64 26  ; field
  store i8 0, ptr %t103
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12525, ptr %t63, i64 27, i1 false)
  ; [sparrow-postgres.adb:387:7]
  ; CALL Require_Connection
  ; apply Require_Connection (procedure)
  call void @sparrow__postgres__require_connection_s2757904373(ptr %this_s12523)
  ; [sparrow-postgres.adb:388:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t107 = load {ptr, ptr}, ptr %sql_s12524
  %t108 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %t107)
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L1631, label %L1632  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1631:
  ; [sparrow-postgres.adb:389:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t111 = getelementptr [22 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd61, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12523, {ptr, ptr} %fat.113)
  br label %L1630
L1632:
  br label %L1630
  ; -- END IF
L1630:
  ; [sparrow-postgres.adb:391:7]
  ; ASSIGN Answer :=
  ; apply PQexec (function)
  %t115 = getelementptr i8, ptr %this_s12523, i64 0  ; field
  %t116 = load i64, ptr %t115  ; .Handle
  %t118 = load {ptr, ptr}, ptr %text_s12526
  %a.data.119 = extractvalue {ptr, ptr} %t118, 0
  %t117 = ptrtoint ptr %a.data.119 to i64  ; 'ADDRESS (array data)
  %t120 = call i64 @sparrow__postgres__pqexec_s3188122551(i64 %t116, i64 %t117)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t120, ptr %answer_s12527  ; assignment
  ; [sparrow-postgres.adb:392:7]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i64, ptr %answer_s12527
  %t124 = icmp eq i64 %t122, 0
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L1634, label %L1635  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1634:
  ; [sparrow-postgres.adb:393:10]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t128 = getelementptr [10 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %t128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr @.bnd62, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12523, {ptr, ptr} %fat.130)
  br label %L1633
L1635:
  br label %L1633
  ; -- END IF
L1633:
  ; [sparrow-postgres.adb:395:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t132 = getelementptr i8, ptr %this_s12523, i64 29  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t132)
  ; [sparrow-postgres.adb:396:7]
  ; ASSIGN .Field_Count :=
  %t134 = getelementptr i8, ptr %this_s12523, i64 66  ; field
  %t135 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t135, ptr %t134  ; assignment
  ; [sparrow-postgres.adb:397:7]
  ; CALL Describe
  ; apply Describe (procedure)
  %t137 = load i64, ptr %answer_s12527
  call void @sparrow__postgres__describe_s2252769884(ptr %this_s12523, i64 %t137, ptr %result_s12525)
  ; [sparrow-postgres.adb:398:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PQresultStatus (function)
  %t139 = load i64, ptr %answer_s12527
  %t140 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t139)
  %t142 = icmp eq i32 %t140, 2
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L1637, label %L1638  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1637:
  ; [sparrow-postgres.adb:399:10]
  ; CALL Take_Rows
  ; apply Take_Rows (procedure)
  %t146 = load i64, ptr %answer_s12527
  call void @sparrow__postgres__take_rows_s2252769884(ptr %this_s12523, i64 %t146, ptr %result_s12525)
  br label %L1636
L1638:
  br label %L1636
  ; -- END IF
L1636:
  ; [sparrow-postgres.adb:401:7]
  ; ASSIGN .As_Text :=
  %t149 = getelementptr i8, ptr %result_s12525, i64 26  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t149  ; assignment
  ; [sparrow-postgres.adb:402:7]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t151 = load i64, ptr %answer_s12527
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t151)
  ret void
}


; ============================================================
; PROCEDURE Unsendable
  ; [sparrow-postgres.adb:408:4]
; ============================================================
; PROCEDURE Bind
  ; [sparrow-postgres.adb:412:4]
; ============================================================
; FUNCTION Next_Type
  ; [sparrow-postgres.adb:437:4]
; ============================================================
; PROCEDURE Added
  ; [sparrow-postgres.adb:442:4]
; ============================================================
; PROCEDURE Append_Integer_Value
  ; [sparrow-postgres.adb:451:4]
; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:471:4]
; ============================================================
; PROCEDURE Add_Bytes
  ; [sparrow-postgres.adb:477:4]
; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:483:4]
; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:488:4]
; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:494:4]
; ============================================================
; PROCEDURE Add_Timestamp
  ; [sparrow-postgres.adb:514:4]
; ============================================================
; PROCEDURE Add_Null
  ; [sparrow-postgres.adb:525:4]
; ============================================================
; PROCEDURE Begin_Array
  ; [sparrow-postgres.adb:530:4]
; ============================================================
; PROCEDURE Element_Added
  ; [sparrow-postgres.adb:547:4]
; ============================================================
; PROCEDURE Add_Element
  ; [sparrow-postgres.adb:555:4]
; ============================================================
; PROCEDURE Add_Element
  ; [sparrow-postgres.adb:561:4]
; ============================================================
; PROCEDURE End_Array
  ; [sparrow-postgres.adb:566:4]
; ============================================================
; PROCEDURE Execute
  ; [sparrow-postgres.adb:580:4]
; ============================================================
; PROCEDURE Sync
  ; [sparrow-postgres.adb:586:4]
; ============================================================
; PROCEDURE Discard_Unsent
  ; [sparrow-postgres.adb:590:4]
; ============================================================
; PROCEDURE Send_Execute
  ; [sparrow-postgres.adb:601:4]
; ============================================================
; PROCEDURE Flush
  ; [sparrow-postgres.adb:645:4]
; ============================================================
; PROCEDURE Add_Field
  ; [sparrow-postgres.adb:694:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__add_field_s2909021430(ptr nonnull noalias %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, ptr nonnull readonly nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %larger_s12597 = alloca {ptr, ptr}
  %t75 = alloca i32
  %t85 = alloca i64  ; element index
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %fields_s12593 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %count_s12594 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %item_s12595 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %added_s12596 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:696:7]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %added_s12596  ; assignment
  ; [sparrow-postgres.adb:697:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %fields_s12593
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check2064
Lorelse_check2064:
  br i1 %t12, label %Lorelse_done2063, label %Lorelse_right2062
Lorelse_right2062:
  %t13 = load i32, ptr %count_s12594, !range !7
  %t15 = load {ptr, ptr}, ptr %fields_s12593
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %t17 = icmp eq ptr %a.data, null
  br i1 %t17, label %L2065, label %L2066, !prof !0
L2065:
  br label %L2067
L2067:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access-to-object attribute prefix is null
  unreachable
L2066:
  %t19 = load {ptr, ptr}, ptr %fields_s12593
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = icmp eq i32 %t13, %a1.last
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Lorelse_merge2068
Lorelse_merge2068:
  br label %Lorelse_done2063
Lorelse_done2063:
  %t26 = phi i1 [ true, %Lorelse_check2064 ], [ %t25, %Lorelse_merge2068 ]
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L2069, label %L2070  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2069:
  ; [sparrow-postgres.adb:698:10]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %count_s12594, !range !7
  %t31 = icmp sge i32 %t29, 67108864
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L2072, label %L2073  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2072:
  ; [sparrow-postgres.adb:699:13]
  ; RETURN from Add_Field
  ret void
L2073:
  br label %L2071
  ; -- END IF
L2071:
  ; [sparrow-postgres.adb:701:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:702:13]
  ; CONST Larger : {ptr, ptr}
  ; [sparrow-postgres.adb:703:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t35 = load {ptr, ptr}, ptr %fields_s12593
  %t36 = inttoptr i64 0 to ptr
  %t38 = extractvalue {ptr, ptr} %t35, 0
  %t37 = icmp eq ptr %t38, %t36
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L2075, label %L2076  ; IF expression condition
L2075:
  %t41 = add i32 0, 4096
  br label %L2077
L2077:
  br label %L2074
L2076:
  %t42 = add i32 0, 2
  %t43 = load i32, ptr %count_s12594, !range !7
  %t45 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t42, i32 %t43)
  %t46 = extractvalue {i32, i1} %t45, 0
  %t47 = extractvalue {i32, i1} %t45, 1
  br i1 %t47, label %L2078, label %L2079, !prof !0
L2078:
  br label %L2067  ; arithmetic overflow
L2079:
  %t48 = add i32 0, 1
  %t50 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t46, i32 %t48)
  %t51 = extractvalue {i32, i1} %t50, 0
  %t52 = extractvalue {i32, i1} %t50, 1
  br i1 %t52, label %L2080, label %L2081, !prof !0
L2080:
  br label %L2067  ; arithmetic overflow
L2081:
  br label %L2082
L2082:
  br label %L2074
L2074:
  %t53 = phi i32 [ %t41, %L2077 ], [ %t51, %L2082 ]
  %t54 = sext i32 1 to i64
  %t55 = sext i32 %t53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 8
  %t61 = icmp slt i64 %t60, 0
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = icmp ugt i64 %t62, 2147483647
  br i1 %t63, label %L2083, label %L2084, !prof !0
L2083:
  br label %L2085
L2085:
  %t64 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t64)  ; aggregate size exceeds INTEGER range
  unreachable
L2084:
  %t65 = add i64 %t62, 8  ; the bounds lead the elements
  %t66 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__postgres__field_array_access, i64 %t65)  ; collection pool
  %t67 = getelementptr i8, ptr %t66, i64 8  ; past the bounds
  %t69 = icmp sgt i32 1, %t53
  br i1 %t69, label %L2086, label %L2087
L2087:
  %t70 = icmp slt i32 1, 1
  br i1 %t70, label %L2090, label %L2088, !prof !0
L2088:
  %t71 = icmp sgt i32 1, 2147483647
  br i1 %t71, label %L2090, label %L2089, !prof !0
L2090:
  br label %L2067  ; aggregate index subtype check
L2089:
  %t72 = icmp slt i32 %t53, 1
  br i1 %t72, label %L2093, label %L2091, !prof !0
L2091:
  %t73 = icmp sgt i32 %t53, 2147483647
  br i1 %t73, label %L2093, label %L2092, !prof !0
L2093:
  br label %L2067  ; aggregate index subtype check
L2092:
  br label %L2086
L2086:
  %t76 = icmp sgt i32 1, %t53
  br i1 %t76, label %L2097, label %L2094, !prof !5  ; -> loop.exit / loop.init
L2094:
  store i32 1, ptr %t75
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2095
L2095:
  %t78 = load i32, ptr %t75
  %t79 = sub i32 %t78, 1
  %t80 = sext i32 %t79 to i64
  %t81 = mul i64 %t80, 8
  %t82 = getelementptr i8, ptr %t67, i64 %t81
  call void @llvm.memset.p0.i64(ptr %t82, i8 0, i64 8, i1 false)  ; array defaults
  %t87 = icmp uge i64 0, 1
  br i1 %t87, label %L2101, label %L2098, !prof !5  ; -> loop.exit / loop.init
L2098:
  store i64 0, ptr %t85
  %iteration.mark.88 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2099
L2099:
  %t89 = load i64, ptr %t85
  %t90 = mul i64 %t89, 8
  %t91 = getelementptr i8, ptr %t82, i64 %t90
  %t92 = add i32 0, 1
  %t95 = icmp sge i32 %t92, 1
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L2103, label %L2102, !prof !1
L2102:
  br label %L2067  ; bound check
L2103:
  %t98 = getelementptr i8, ptr %t91, i64 0  ; Position default
  store i32 %t92, ptr %t98
  %t102 = icmp sge i32 -1, -1
  %t103 = icmp sle i32 -1, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L2105, label %L2104, !prof !1
L2104:
  br label %L2067  ; bound check
L2105:
  %t105 = getelementptr i8, ptr %t91, i64 4  ; Length default
  store i32 -1, ptr %t105
  br label %L2100
L2100:
  %t106 = add nuw i64 %t89, 1
  store i64 %t106, ptr %t85
  %t107 = icmp ult i64 %t106, 1
  br i1 %t107, label %L2099, label %L2101
L2101:
  br label %L2096
L2096:
  %t108 = icmp eq i32 %t78, %t53
  br i1 %t108, label %L2097, label %L2106  ; -> loop.exit / loop.inc
L2106:
  %t109 = add nsw i32 %t78, 1
  store i32 %t109, ptr %t75
  br label %L2095
L2097:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t53, ptr %a1.last.addr.112
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t67, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.115 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %t120 = icmp sgt i32 %a1.first, %a1.last.119
  br i1 %t120, label %L2107, label %L2108
L2108:
  %t123 = icmp sge i32 %a1.first, 1
  %t124 = icmp sle i32 %a1.first, 2147483647
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L2110, label %L2109, !prof !1
L2109:
  br label %L2067  ; bound check
L2110:
  %t128 = icmp sge i32 %a1.last.119, 1
  %t129 = icmp sle i32 %a1.last.119, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L2112, label %L2111, !prof !1
L2111:
  br label %L2067  ; bound check
L2112:
  br label %L2107
L2107:
  %t131 = sext i32 %a1.first to i64
  %t132 = sext i32 %a1.last.119 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = mul i64 %t136, 8  ; * element size
  %t138 = getelementptr i8, ptr %t66, i64 8  ; past the bounds
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %t66, i32 0
  store i32 %a1.first, ptr %a1.first.addr.139
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %t66, i32 1
  store i32 %a1.last.119, ptr %a1.last.addr.140
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr %t66, 1
  store {ptr, ptr} %fat.142, ptr %larger_s12597
  ; [sparrow-postgres.adb:705:13]
  ; IF statement
  ; -- evaluate condition
  %t143 = load {ptr, ptr}, ptr %fields_s12593
  %t144 = inttoptr i64 0 to ptr
  %t146 = extractvalue {ptr, ptr} %t143, 0
  %t145 = icmp ne ptr %t146, %t144
  %t147 = zext i1 %t145 to i8
  %t148 = icmp ne i8 %t147, 0
  br i1 %t148, label %L2114, label %L2115  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2114:
  ; [sparrow-postgres.adb:706:16]
  ; ASSIGN indexed/slice :=
  %t149 = load {ptr, ptr}, ptr %larger_s12597
  %a.data.150 = extractvalue {ptr, ptr} %t149, 0
  %a.bounds.151 = extractvalue {ptr, ptr} %t149, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp eq ptr %a.data.150, null
  br i1 %t156, label %L2116, label %L2117, !prof !0
L2116:
  br label %L2067  ; access check (null dereference)
L2117:
  %t157 = add i32 0, 1
  %t158 = load i32, ptr %count_s12594, !range !7
  %t159 = sext i32 %t157 to i64
  %t160 = sext i32 %t158 to i64
  %t161 = sext i32 %a1.first.153 to i64
  %t162 = sext i32 %a1.last.155 to i64
  %t163 = icmp slt i64 %t159, %t161
  %t164 = icmp sgt i64 %t159, %t162
  %t165 = or i1 %t163, %t164
  %t166 = icmp slt i64 %t160, %t161
  %t167 = or i1 %t165, %t166
  %t168 = icmp sgt i64 %t160, %t162
  %t169 = or i1 %t167, %t168
  %t170 = icmp sle i64 %t159, %t160
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L2118, label %L2119, !prof !0
L2118:
  br label %L2067  ; slice bound outside array
L2119:
  %t172 = sub i64 %t159, %t161  ; slice start - array low
  %t173 = sext i64 %t159 to i128
  %t174 = sext i64 %t160 to i128
  %t175 = sub i128 %t174, %t173
  %t176 = add i128 %t175, 1
  %t177 = icmp sgt i128 %t173, %t174
  %t178 = select i1 %t177, i128 0, i128 %t176
  %t179 = trunc i128 %t178 to i64
  %t180 = load {ptr, ptr}, ptr %fields_s12593
  %a.data.181 = extractvalue {ptr, ptr} %t180, 0
  %a.bounds.182 = extractvalue {ptr, ptr} %t180, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %t187 = icmp eq ptr %a.data.181, null
  br i1 %t187, label %L2120, label %L2121, !prof !0
L2120:
  br label %L2067  ; access check (null dereference)
L2121:
  %t188 = add i32 0, 1
  %t189 = load i32, ptr %count_s12594, !range !7
  %t190 = sext i32 %t188 to i64
  %t191 = sext i32 %t189 to i64
  %t192 = sext i32 %a1.first.184 to i64
  %t193 = sext i32 %a1.last.186 to i64
  %t194 = icmp slt i64 %t190, %t192
  %t195 = icmp sgt i64 %t190, %t193
  %t196 = or i1 %t194, %t195
  %t197 = icmp slt i64 %t191, %t192
  %t198 = or i1 %t196, %t197
  %t199 = icmp sgt i64 %t191, %t193
  %t200 = or i1 %t198, %t199
  %t201 = icmp sle i64 %t190, %t191
  %t202 = and i1 %t200, %t201
  br i1 %t202, label %L2122, label %L2123, !prof !0
L2122:
  br label %L2067  ; slice bound outside array
L2123:
  %t203 = sub i64 %t190, %t192  ; slice start - array low
  %t204 = sext i64 %t190 to i128
  %t205 = sext i64 %t191 to i128
  %t206 = sub i128 %t205, %t204
  %t207 = add i128 %t206, 1
  %t208 = icmp sgt i128 %t204, %t205
  %t209 = select i1 %t208, i128 0, i128 %t207
  %t210 = trunc i128 %t209 to i64
  %t211 = icmp ne i64 %t210, %t179
  br i1 %t211, label %L2124, label %L2125, !prof !0
L2124:
  br label %L2067  ; length check failed
L2125:
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data.150, i64 %t172  ; &A (component)
  %a.elt.addr.213 = getelementptr inbounds [8 x i8], ptr %a.data.181, i64 %t203  ; &A (component)
  %t214 = mul i64 %t179, 8  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.213, i64 %t214, i1 false)
  ; [sparrow-postgres.adb:707:16]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.216 = load {ptr, ptr}, ptr %fields_s12593
  %a.data.217 = extractvalue {ptr, ptr} %fat.216, 0
  %t218 = icmp eq ptr %a.data.217, null
  br i1 %t218, label %L2126, label %L2127
L2127:
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.216, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = sext i32 %a1.first.221 to i64
  %t225 = sext i32 %a1.last.223 to i64
  %t226 = sub i64 %t225, %t224
  %t227 = add i64 %t226, 1
  %t228 = icmp sgt i64 %t224, %t225
  %t229 = select i1 %t228, i64 0, i64 %t227
  %t230 = icmp slt i64 %t229, 0
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t232 = mul i64 %t231, 8  ; * element size
  %t233 = add i64 %t232, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__postgres__field_array_access, ptr %a.bounds.219, i64 %t233)
  br label %L2126
L2126:
  store {ptr, ptr} zeroinitializer, ptr %fields_s12593
  br label %L2113
L2115:
  br label %L2113
  ; -- END IF
L2113:
  ; [sparrow-postgres.adb:709:13]
  ; ASSIGN Fields :=
  %t234 = load {ptr, ptr}, ptr %larger_s12597
  store {ptr, ptr} %t234, ptr %fields_s12593  ; assignment
  br label %L2061
L2070:
  br label %L2061
  ; -- END IF
L2061:
  ; [sparrow-postgres.adb:712:7]
  ; ASSIGN Count :=
  %t236 = load i32, ptr %count_s12594, !range !7
  %t237 = add i32 0, 1
  %t239 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t236, i32 %t237)
  %t240 = extractvalue {i32, i1} %t239, 0
  %t241 = extractvalue {i32, i1} %t239, 1
  br i1 %t241, label %L2128, label %L2129, !prof !0
L2128:
  br label %L2067  ; arithmetic overflow
L2129:
  %t245 = icmp sge i32 %t240, 0
  %t246 = icmp sle i32 %t240, 2147483647
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L2131, label %L2130, !prof !1
L2130:
  br label %L2067  ; bound check
L2131:
  store i32 %t240, ptr %count_s12594  ; assignment
  ; [sparrow-postgres.adb:713:7]
  ; ASSIGN indexed/slice :=
  %t248 = load {ptr, ptr}, ptr %fields_s12593
  %a.data.249 = extractvalue {ptr, ptr} %t248, 0
  %a.bounds.250 = extractvalue {ptr, ptr} %t248, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %t255 = icmp eq ptr %a.data.249, null
  br i1 %t255, label %L2132, label %L2133, !prof !0
L2132:
  br label %L2067  ; access check (null dereference)
L2133:
  %t256 = load i32, ptr %count_s12594, !range !7
  %a.last = sext i32 %t256 to i64
  %t258 = sext i32 %a1.first.252 to i64
  %t259 = sext i32 %a1.last.254 to i64
  %index.offset = sub i64 %a.last, %t258  ; index - first
  %t261 = sub i64 %t259, %t258
  %t262 = add i64 %t261, 1
  %t263 = icmp slt i64 %t262, 1
  %index.room = select i1 %t263, i64 0, i64 %t262  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2134, label %L2135, !prof !0
L2134:
  br label %L2067  ; index check failed
L2135:
  %t266 = sext i32 %t256 to i64
  %t267 = sext i32 %a1.first.252 to i64
  %elt.offset = sub nsw i64 %t266, %t267  ; index - A'FIRST
  %a.elt.addr.269 = getelementptr inbounds [8 x i8], ptr %a.data.249, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.269, ptr %item_s12595, i64 8, i1 false)
  ; [sparrow-postgres.adb:714:7]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %added_s12596  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Take_Rows
  ; [sparrow-postgres.adb:718:4]
; ============================================================
define linkonce_odr void @sparrow__postgres__take_rows_s2252769884(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %source_s12599 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %rows_s12601 = alloca i32
  %columns_s12602 = alloca i32
  %added_s12603 = alloca i8, align 4
  %column_s12604 = alloca i32  ; loop parameter
  %ss.mark.37 = alloca { ptr, i64, i64 }
  %ss.mark.39 = alloca { ptr, i64, i64 }
  %name_s12605 = alloca {ptr, ptr}
  %start_s12606 = alloca i32
  %t73 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t77 = alloca i32  ; copy-in/copy-out temp
  %t79 = alloca [8 x i8]  ; record aggregate
  %t103 = alloca i8  ; copy-in/copy-out temp
  %column_s12607 = alloca i32  ; loop parameter
  %start_s12608 = alloca i32
  %t172 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t176 = alloca i32  ; copy-in/copy-out temp
  %t178 = alloca [8 x i8]  ; record aggregate
  %t189 = alloca i8  ; copy-in/copy-out temp
  %row_s12609 = alloca i32  ; loop parameter
  %ss.mark.249 = alloca { ptr, i64, i64 }
  %column_s12610 = alloca i32  ; loop parameter
  %ss.mark.261 = alloca { ptr, i64, i64 }
  %t273 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t277 = alloca i32  ; copy-in/copy-out temp
  %t281 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.297 = alloca { ptr, i64, i64 }
  %length_s12611 = alloca i32
  %bytes_s12612 = alloca {ptr, ptr}
  %start_s12613 = alloca i32
  %t342 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t346 = alloca i32  ; copy-in/copy-out temp
  %t348 = alloca [8 x i8]  ; record aggregate
  %t354 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2137, label %L2136, !prof !1  ; stack extent probe
L2136:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2137
L2137:
  %this_s12598 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %source_s12599
  %result_s12600 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:719:7]
  ; CONST Rows : i32
  ; apply PQntuples (function)
  %t7 = load i64, ptr %source_s12599
  %t8 = call i32 @sparrow__postgres__pqntuples_s2296585664(i64 %t7)
  ; bound check omitted: the operands confine the value to int
  store i32 %t8, ptr %rows_s12601
  ; [sparrow-postgres.adb:720:7]
  ; CONST Columns : i32
  ; apply PQnfields (function)
  %t9 = load i64, ptr %source_s12599
  %t10 = call i32 @sparrow__postgres__pqnfields_s2296585664(i64 %t9)
  ; bound check omitted: the operands confine the value to int
  store i32 %t10, ptr %columns_s12602
  ; [sparrow-postgres.adb:721:7]
  ; VAR Added : i8
  ; [sparrow-postgres.adb:724:7]
  ; ASSIGN .First_Name :=
  %t12 = getelementptr i8, ptr %result_s12600, i64 22  ; field
  %t14 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t15 = load i32, ptr %t14  ; .Field_Count
  %t16 = add i32 0, 1
  %t18 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 %t16)
  %t19 = extractvalue {i32, i1} %t18, 0
  %t20 = extractvalue {i32, i1} %t18, 1
  br i1 %t20, label %L2138, label %L2139, !prof !0
L2138:
  br label %L2140
L2140:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; arithmetic overflow
  unreachable
L2139:
  %t24 = icmp sge i32 %t19, 0
  %t25 = icmp sle i32 %t19, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L2142, label %L2141, !prof !1
L2141:
  br label %L2140  ; bound check
L2142:
  store i32 %t19, ptr %t12  ; assignment
  ; [sparrow-postgres.adb:725:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t27 = add i32 0, 0
  %t28 = load i32, ptr %columns_s12602
  %t29 = add i32 0, 1
  %t31 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L2143, label %L2144, !prof !0
L2143:
  br label %L2140  ; arithmetic overflow
L2144:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t27, %t32
  br i1 %Column.range.null, label %L2148, label %L2145, !prof !5  ; -> loop.exit / loop.init
L2145:
  store i32 %t27, ptr %column_s12604
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2146
L2146:
  %t36 = load i32, ptr %column_s12604
  %ss.mark.entry.38 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.38, ptr %ss.mark.37
  ; [sparrow-postgres.adb:726:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.40 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.40, ptr %ss.mark.39
  ; [sparrow-postgres.adb:727:13]
  ; CONST Name : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQfname (function)
  %t41 = load i64, ptr %source_s12599
  %t42 = load i32, ptr %column_s12604
  %t43 = call i64 @sparrow__postgres__pqfname_s3292390774(i64 %t41, i32 %t42)
  %t44 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t43)
  store {ptr, ptr} %t44, ptr %name_s12605  ; the object IS the result
  ; [sparrow-postgres.adb:728:13]
  ; CONST Start : i32
  %t46 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t47 = getelementptr i8, ptr %t46, i64 16  ; field
  %t48 = load i32, ptr %t47  ; .Length
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L2149, label %L2150, !prof !0
L2149:
  br label %L2140  ; arithmetic overflow
L2150:
  %t56 = icmp sge i32 %t52, 1
  %t57 = icmp sle i32 %t52, 2147483647
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L2152, label %L2151, !prof !1
L2151:
  br label %L2140  ; bound check
L2152:
  store i32 %t52, ptr %start_s12606
  ; [sparrow-postgres.adb:730:13]
  ; CALL Append
  ; apply Append (procedure)
  %t60 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t61 = load {ptr, ptr}, ptr %name_s12605
  call void @sparrow__buffers__append_s3228682939(ptr %t60, {ptr, ptr} %t61)
  ; [sparrow-postgres.adb:731:13]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t64 = getelementptr i8, ptr %t63, i64 20  ; field
  %t65 = load i8, ptr %t64  ; .Overflowed
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L2154, label %L2155  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2154:
  ; [sparrow-postgres.adb:732:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t68 = getelementptr [32 x i8], ptr @.str56, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd70, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat)
  br label %L2153
L2155:
  br label %L2153
  ; -- END IF
L2153:
  ; [sparrow-postgres.adb:734:13]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t72 = getelementptr i8, ptr %this_s12598, i64 50  ; field
  %t74 = load {ptr, ptr}, ptr %t72
  store {ptr, ptr} %t74, ptr %t73  ; copy-in
  %t76 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t78 = load i32, ptr %t76
  store i32 %t78, ptr %t77  ; copy-in
  %t80 = getelementptr i8, ptr %t79, i64 0  ; field
  %t81 = load i32, ptr %start_s12606, !range !8
  store i32 %t81, ptr %t80
  %t82 = getelementptr i8, ptr %t79, i64 4  ; field
  %t84 = load {ptr, ptr}, ptr %name_s12605
  %a.bounds = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t90 = sext i32 %a1.first to i64
  %t91 = sext i32 %a1.last to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = trunc i64 %t95 to i32
  %t99 = icmp sge i32 %t96, -1
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L2157, label %L2156, !prof !1
L2156:
  br label %L2140  ; bound check
L2157:
  store i32 %t96, ptr %t82
  %t104 = load i8, ptr %added_s12603
  store i8 %t104, ptr %t103  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t73, ptr %t77, ptr %t79, ptr %t103)
  %t105 = load {ptr, ptr}, ptr %t73  ; copy-out
  store {ptr, ptr} %t105, ptr %t72  ; OUT param copy-back
  %t106 = load i32, ptr %t77  ; copy-out
  %t109 = icmp sge i32 %t106, 0
  %t110 = icmp sle i32 %t106, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L2159, label %L2158, !prof !1
L2158:
  br label %L2140  ; bound check
L2159:
  store i32 %t106, ptr %t76  ; OUT param copy-back
  %t112 = load i8, ptr %t103  ; copy-out
  %t115 = sext i8 %t112 to i32
  %t116 = icmp sge i32 %t115, 0
  %t117 = icmp sle i32 %t115, 1
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L2161, label %L2160, !prof !1
L2160:
  br label %L2140  ; bound check
L2161:
  store i8 %t112, ptr %added_s12603  ; OUT param copy-back
  ; [sparrow-postgres.adb:735:13]
  ; IF statement
  ; -- evaluate condition
  %t119 = load i8, ptr %added_s12603
  %t121 = icmp ne i8 %t119, 0
  %t122 = xor i1 %t121, 1
  %t120 = zext i1 %t122 to i8
  %t123 = icmp ne i8 %t120, 0
  br i1 %t123, label %L2163, label %L2164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2163:
  ; [sparrow-postgres.adb:736:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t125 = getelementptr [30 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %t125, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr @.bnd71, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat.127)
  br label %L2162
L2164:
  br label %L2162
  ; -- END IF
L2162:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.39
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.129 = load { ptr, i64, i64 }, ptr %ss.mark.37
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.129)  ; secondary stack master left
  br label %L2147
L2147:
  %Column.at.last = icmp eq i32 %t36, %t32
  br i1 %Column.at.last, label %L2148, label %L2165  ; -> loop.exit / loop.inc
L2165:
  %t131 = add nsw i32 %t36, 1
  store i32 %t131, ptr %column_s12604
  br label %L2146
L2148:
  ; [sparrow-postgres.adb:740:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t132 = add i32 0, 0
  %t133 = load i32, ptr %columns_s12602
  %t134 = add i32 0, 1
  %t136 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t133, i32 %t134)
  %t137 = extractvalue {i32, i1} %t136, 0
  %t138 = extractvalue {i32, i1} %t136, 1
  br i1 %t138, label %L2166, label %L2167, !prof !0
L2166:
  br label %L2140  ; arithmetic overflow
L2167:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null.139 = icmp sgt i32 %t132, %t137
  br i1 %Column.range.null.139, label %L2171, label %L2168, !prof !5  ; -> loop.exit / loop.init
L2168:
  store i32 %t132, ptr %column_s12607
  %iteration.mark.140 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2169
L2169:
  %t141 = load i32, ptr %column_s12607
  ; [sparrow-postgres.adb:741:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:742:13]
  ; CONST Start : i32
  %t143 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t144 = getelementptr i8, ptr %t143, i64 16  ; field
  %t145 = load i32, ptr %t144  ; .Length
  %t146 = add i32 0, 1
  %t148 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t145, i32 %t146)
  %t149 = extractvalue {i32, i1} %t148, 0
  %t150 = extractvalue {i32, i1} %t148, 1
  br i1 %t150, label %L2172, label %L2173, !prof !0
L2172:
  br label %L2140  ; arithmetic overflow
L2173:
  %t153 = icmp sge i32 %t149, 1
  %t154 = icmp sle i32 %t149, 2147483647
  %t155 = and i1 %t153, %t154
  br i1 %t155, label %L2175, label %L2174, !prof !1
L2174:
  br label %L2140  ; bound check
L2175:
  store i32 %t149, ptr %start_s12608
  ; [sparrow-postgres.adb:744:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t157 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  ; apply Unsigned_32 (type conversion)
  ; apply PQftype (function)
  %t158 = load i64, ptr %source_s12599
  %t159 = load i32, ptr %column_s12607
  %t160 = call i32 @sparrow__postgres__pqftype_s2986381035(i64 %t158, i32 %t159)
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t157, i32 %t160)
  ; [sparrow-postgres.adb:745:13]
  ; IF statement
  ; -- evaluate condition
  %t162 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t163 = getelementptr i8, ptr %t162, i64 20  ; field
  %t164 = load i8, ptr %t163  ; .Overflowed
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L2177, label %L2178  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2177:
  ; [sparrow-postgres.adb:746:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t167 = getelementptr [32 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %t167, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr @.bnd72, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat.169)
  br label %L2176
L2178:
  br label %L2176
  ; -- END IF
L2176:
  ; [sparrow-postgres.adb:748:13]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t171 = getelementptr i8, ptr %this_s12598, i64 50  ; field
  %t173 = load {ptr, ptr}, ptr %t171
  store {ptr, ptr} %t173, ptr %t172  ; copy-in
  %t175 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t177 = load i32, ptr %t175
  store i32 %t177, ptr %t176  ; copy-in
  %t179 = getelementptr i8, ptr %t178, i64 0  ; field
  %t180 = load i32, ptr %start_s12608, !range !8
  store i32 %t180, ptr %t179
  %t181 = getelementptr i8, ptr %t178, i64 4  ; field
  %t182 = add i32 0, 4
  %t185 = icmp sge i32 %t182, -1
  %t186 = icmp sle i32 %t182, 2147483647
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L2180, label %L2179, !prof !1
L2179:
  br label %L2140  ; bound check
L2180:
  store i32 %t182, ptr %t181
  %t190 = load i8, ptr %added_s12603
  store i8 %t190, ptr %t189  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t172, ptr %t176, ptr %t178, ptr %t189)
  %t191 = load {ptr, ptr}, ptr %t172  ; copy-out
  store {ptr, ptr} %t191, ptr %t171  ; OUT param copy-back
  %t192 = load i32, ptr %t176  ; copy-out
  %t195 = icmp sge i32 %t192, 0
  %t196 = icmp sle i32 %t192, 2147483647
  %t197 = and i1 %t195, %t196
  br i1 %t197, label %L2182, label %L2181, !prof !1
L2181:
  br label %L2140  ; bound check
L2182:
  store i32 %t192, ptr %t175  ; OUT param copy-back
  %t198 = load i8, ptr %t189  ; copy-out
  %t201 = sext i8 %t198 to i32
  %t202 = icmp sge i32 %t201, 0
  %t203 = icmp sle i32 %t201, 1
  %t204 = and i1 %t202, %t203
  br i1 %t204, label %L2184, label %L2183, !prof !1
L2183:
  br label %L2140  ; bound check
L2184:
  store i8 %t198, ptr %added_s12603  ; OUT param copy-back
  ; [sparrow-postgres.adb:749:13]
  ; IF statement
  ; -- evaluate condition
  %t205 = load i8, ptr %added_s12603
  %t207 = icmp ne i8 %t205, 0
  %t208 = xor i1 %t207, 1
  %t206 = zext i1 %t208 to i8
  %t209 = icmp ne i8 %t206, 0
  br i1 %t209, label %L2186, label %L2187  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2186:
  ; [sparrow-postgres.adb:750:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t211 = getelementptr [30 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd73, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat.213)
  br label %L2185
L2187:
  br label %L2185
  ; -- END IF
L2185:
  br label %L2170
L2170:
  %Column.at.last.214 = icmp eq i32 %t141, %t137
  br i1 %Column.at.last.214, label %L2171, label %L2188  ; -> loop.exit / loop.inc
L2188:
  %t215 = add nsw i32 %t141, 1
  store i32 %t215, ptr %column_s12607
  br label %L2169
L2171:
  ; [sparrow-postgres.adb:755:7]
  ; ASSIGN .First_Field :=
  %t217 = getelementptr i8, ptr %result_s12600, i64 6  ; field
  %t219 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t220 = load i32, ptr %t219  ; .Field_Count
  %t221 = add i32 0, 1
  %t223 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t220, i32 %t221)
  %t224 = extractvalue {i32, i1} %t223, 0
  %t225 = extractvalue {i32, i1} %t223, 1
  br i1 %t225, label %L2189, label %L2190, !prof !0
L2189:
  br label %L2140  ; arithmetic overflow
L2190:
  %t228 = icmp sge i32 %t224, 1
  %t229 = icmp sle i32 %t224, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L2192, label %L2191, !prof !1
L2191:
  br label %L2140  ; bound check
L2192:
  store i32 %t224, ptr %t217  ; assignment
  ; [sparrow-postgres.adb:756:7]
  ; ASSIGN .Column_Count :=
  %t232 = getelementptr i8, ptr %result_s12600, i64 14  ; field
  ; apply NATURAL (type conversion)
  %t233 = load i32, ptr %columns_s12602
  %t236 = icmp sge i32 %t233, 0
  %t237 = icmp sle i32 %t233, 2147483647
  %t238 = and i1 %t236, %t237
  br i1 %t238, label %L2194, label %L2193, !prof !1
L2193:
  br label %L2140  ; bound check
L2194:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t233, ptr %t232  ; assignment
  ; [sparrow-postgres.adb:757:7]
  ; FOR Row IN  ... LOOP
  ; -- storage for loop parameter Row
  ; -- compute range bounds
  %t239 = add i32 0, 0
  %t240 = load i32, ptr %rows_s12601
  %t241 = add i32 0, 1
  %t243 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t240, i32 %t241)
  %t244 = extractvalue {i32, i1} %t243, 0
  %t245 = extractvalue {i32, i1} %t243, 1
  br i1 %t245, label %L2195, label %L2196, !prof !0
L2195:
  br label %L2140  ; arithmetic overflow
L2196:
  ; -- loop.entry: no iteration at all if the range is null
  %Row.range.null = icmp sgt i32 %t239, %t244
  br i1 %Row.range.null, label %L2200, label %L2197, !prof !5  ; -> loop.exit / loop.init
L2197:
  store i32 %t239, ptr %row_s12609
  %iteration.mark.247 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2198
L2198:
  %t248 = load i32, ptr %row_s12609
  %ss.mark.entry.250 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.250, ptr %ss.mark.249
  ; [sparrow-postgres.adb:758:10]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t251 = add i32 0, 0
  %t252 = load i32, ptr %columns_s12602
  %t253 = add i32 0, 1
  %t255 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t252, i32 %t253)
  %t256 = extractvalue {i32, i1} %t255, 0
  %t257 = extractvalue {i32, i1} %t255, 1
  br i1 %t257, label %L2201, label %L2202, !prof !0
L2201:
  br label %L2140  ; arithmetic overflow
L2202:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null.258 = icmp sgt i32 %t251, %t256
  br i1 %Column.range.null.258, label %L2206, label %L2203, !prof !5  ; -> loop.exit / loop.init
L2203:
  store i32 %t251, ptr %column_s12610
  %iteration.mark.259 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L2204
L2204:
  %t260 = load i32, ptr %column_s12610
  %ss.mark.entry.262 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.262, ptr %ss.mark.261
  ; [sparrow-postgres.adb:759:13]
  ; IF statement
  ; -- evaluate condition
  ; apply PQgetisnull (function)
  %t263 = load i64, ptr %source_s12599
  %t264 = load i32, ptr %row_s12609
  %t265 = load i32, ptr %column_s12610
  %t266 = call i32 @sparrow__postgres__pqgetisnull_s3011166630(i64 %t263, i32 %t264, i32 %t265)
  %t267 = add i32 0, 1
  %t268 = icmp eq i32 %t266, %t267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br i1 %t270, label %L2208, label %L2209  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2208:
  ; [sparrow-postgres.adb:760:16]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t272 = getelementptr i8, ptr %this_s12598, i64 50  ; field
  %t274 = load {ptr, ptr}, ptr %t272
  store {ptr, ptr} %t274, ptr %t273  ; copy-in
  %t276 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t278 = load i32, ptr %t276
  store i32 %t278, ptr %t277  ; copy-in
  ; apply Field (type conversion)
  %t282 = load i8, ptr %added_s12603
  store i8 %t282, ptr %t281  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t273, ptr %t277, ptr @sparrow__postgres_wire__null_field, ptr %t281)
  %t283 = load {ptr, ptr}, ptr %t273  ; copy-out
  store {ptr, ptr} %t283, ptr %t272  ; OUT param copy-back
  %t284 = load i32, ptr %t277  ; copy-out
  %t287 = icmp sge i32 %t284, 0
  %t288 = icmp sle i32 %t284, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L2211, label %L2210, !prof !1
L2210:
  br label %L2140  ; bound check
L2211:
  store i32 %t284, ptr %t276  ; OUT param copy-back
  %t290 = load i8, ptr %t281  ; copy-out
  %t293 = sext i8 %t290 to i32
  %t294 = icmp sge i32 %t293, 0
  %t295 = icmp sle i32 %t293, 1
  %t296 = and i1 %t294, %t295
  br i1 %t296, label %L2213, label %L2212, !prof !1
L2212:
  br label %L2140  ; bound check
L2213:
  store i8 %t290, ptr %added_s12603  ; OUT param copy-back
  br label %L2207
L2209:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:762:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.298 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.298, ptr %ss.mark.297
  ; [sparrow-postgres.adb:763:19]
  ; CONST Length : i32
  ; apply NATURAL (type conversion)
  ; apply PQgetlength (function)
  %t299 = load i64, ptr %source_s12599
  %t300 = load i32, ptr %row_s12609
  %t301 = load i32, ptr %column_s12610
  %t302 = call i32 @sparrow__postgres__pqgetlength_s3011166630(i64 %t299, i32 %t300, i32 %t301)
  %t305 = icmp sge i32 %t302, 0
  %t306 = icmp sle i32 %t302, 2147483647
  %t307 = and i1 %t305, %t306
  br i1 %t307, label %L2215, label %L2214, !prof !1
L2214:
  br label %L2140  ; bound check
L2215:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t302, ptr %length_s12611
  ; [sparrow-postgres.adb:764:19]
  ; CONST Bytes : {ptr, ptr}
  ; apply From_C (function)
  ; apply PQgetvalue (function)
  %t308 = load i64, ptr %source_s12599
  %t309 = load i32, ptr %row_s12609
  %t310 = load i32, ptr %column_s12610
  %t311 = call i64 @sparrow__postgres__pqgetvalue_s3837083093(i64 %t308, i32 %t309, i32 %t310)
  %t312 = load i32, ptr %length_s12611, !range !7
  %t313 = call {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64 %t311, i32 %t312)
  store {ptr, ptr} %t313, ptr %bytes_s12612  ; the object IS the result
  ; [sparrow-postgres.adb:765:19]
  ; CONST Start : i32
  %t315 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t316 = getelementptr i8, ptr %t315, i64 16  ; field
  %t317 = load i32, ptr %t316  ; .Length
  %t318 = add i32 0, 1
  %t320 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t317, i32 %t318)
  %t321 = extractvalue {i32, i1} %t320, 0
  %t322 = extractvalue {i32, i1} %t320, 1
  br i1 %t322, label %L2216, label %L2217, !prof !0
L2216:
  br label %L2140  ; arithmetic overflow
L2217:
  %t325 = icmp sge i32 %t321, 1
  %t326 = icmp sle i32 %t321, 2147483647
  %t327 = and i1 %t325, %t326
  br i1 %t327, label %L2219, label %L2218, !prof !1
L2218:
  br label %L2140  ; bound check
L2219:
  store i32 %t321, ptr %start_s12613
  ; [sparrow-postgres.adb:767:19]
  ; CALL Append
  ; apply Append (procedure)
  %t329 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t330 = load {ptr, ptr}, ptr %bytes_s12612
  call void @sparrow__buffers__append_s3228682939(ptr %t329, {ptr, ptr} %t330)
  ; [sparrow-postgres.adb:768:19]
  ; IF statement
  ; -- evaluate condition
  %t332 = getelementptr i8, ptr %this_s12598, i64 29  ; field
  %t333 = getelementptr i8, ptr %t332, i64 20  ; field
  %t334 = load i8, ptr %t333  ; .Overflowed
  %t335 = icmp ne i8 %t334, 0
  br i1 %t335, label %L2221, label %L2222  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2221:
  ; [sparrow-postgres.adb:769:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t337 = getelementptr [32 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.338 = insertvalue {ptr, ptr} undef, ptr %t337, 0
  %fat.339 = insertvalue {ptr, ptr} %fat.data.338, ptr @.bnd74, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat.339)
  br label %L2220
L2222:
  br label %L2220
  ; -- END IF
L2220:
  ; [sparrow-postgres.adb:771:19]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t341 = getelementptr i8, ptr %this_s12598, i64 50  ; field
  %t343 = load {ptr, ptr}, ptr %t341
  store {ptr, ptr} %t343, ptr %t342  ; copy-in
  %t345 = getelementptr i8, ptr %this_s12598, i64 66  ; field
  %t347 = load i32, ptr %t345
  store i32 %t347, ptr %t346  ; copy-in
  %t349 = getelementptr i8, ptr %t348, i64 0  ; field
  %t350 = load i32, ptr %start_s12613, !range !8
  store i32 %t350, ptr %t349
  %t351 = getelementptr i8, ptr %t348, i64 4  ; field
  %t352 = load i32, ptr %length_s12611, !range !7
  store i32 %t352, ptr %t351
  %t355 = load i8, ptr %added_s12603
  store i8 %t355, ptr %t354  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t342, ptr %t346, ptr %t348, ptr %t354)
  %t356 = load {ptr, ptr}, ptr %t342  ; copy-out
  store {ptr, ptr} %t356, ptr %t341  ; OUT param copy-back
  %t357 = load i32, ptr %t346  ; copy-out
  %t360 = icmp sge i32 %t357, 0
  %t361 = icmp sle i32 %t357, 2147483647
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L2224, label %L2223, !prof !1
L2223:
  br label %L2140  ; bound check
L2224:
  store i32 %t357, ptr %t345  ; OUT param copy-back
  %t363 = load i8, ptr %t354  ; copy-out
  %t366 = sext i8 %t363 to i32
  %t367 = icmp sge i32 %t366, 0
  %t368 = icmp sle i32 %t366, 1
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L2226, label %L2225, !prof !1
L2225:
  br label %L2140  ; bound check
L2226:
  store i8 %t363, ptr %added_s12603  ; OUT param copy-back
  %ss.mark.held.370 = load { ptr, i64, i64 }, ptr %ss.mark.297
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.370)  ; secondary stack master left
  br label %L2207
  ; -- END IF
L2207:
  ; [sparrow-postgres.adb:774:13]
  ; IF statement
  ; -- evaluate condition
  %t371 = load i8, ptr %added_s12603
  %t373 = icmp ne i8 %t371, 0
  %t374 = xor i1 %t373, 1
  %t372 = zext i1 %t374 to i8
  %t375 = icmp ne i8 %t372, 0
  br i1 %t375, label %L2228, label %L2229  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2228:
  ; [sparrow-postgres.adb:775:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t377 = getelementptr [30 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.378 = insertvalue {ptr, ptr} undef, ptr %t377, 0
  %fat.379 = insertvalue {ptr, ptr} %fat.data.378, ptr @.bnd75, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12598, {ptr, ptr} %fat.379)
  br label %L2227
L2229:
  br label %L2227
  ; -- END IF
L2227:
  %ss.mark.held.380 = load { ptr, i64, i64 }, ptr %ss.mark.261
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.380)  ; secondary stack master left
  br label %L2205
L2205:
  %Column.at.last.381 = icmp eq i32 %t260, %t256
  br i1 %Column.at.last.381, label %L2206, label %L2230  ; -> loop.exit / loop.inc
L2230:
  %t382 = add nsw i32 %t260, 1
  store i32 %t382, ptr %column_s12610
  br label %L2204
L2206:
  ; [sparrow-postgres.adb:778:10]
  ; ASSIGN .Row_Count :=
  %t384 = getelementptr i8, ptr %result_s12600, i64 10  ; field
  %t386 = getelementptr i8, ptr %result_s12600, i64 10  ; field
  %t387 = load i32, ptr %t386  ; .Row_Count
  %t388 = add i32 0, 1
  %t390 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t387, i32 %t388)
  %t391 = extractvalue {i32, i1} %t390, 0
  %t392 = extractvalue {i32, i1} %t390, 1
  br i1 %t392, label %L2231, label %L2232, !prof !0
L2231:
  br label %L2140  ; arithmetic overflow
L2232:
  %t395 = icmp sge i32 %t391, 0
  %t396 = icmp sle i32 %t391, 2147483647
  %t397 = and i1 %t395, %t396
  br i1 %t397, label %L2234, label %L2233, !prof !1
L2233:
  br label %L2140  ; bound check
L2234:
  store i32 %t391, ptr %t384  ; assignment
  %ss.mark.held.398 = load { ptr, i64, i64 }, ptr %ss.mark.249
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.398)  ; secondary stack master left
  br label %L2199
L2199:
  %Row.at.last = icmp eq i32 %t248, %t244
  br i1 %Row.at.last, label %L2200, label %L2235  ; -> loop.exit / loop.inc
L2235:
  %t400 = add nsw i32 %t248, 1
  store i32 %t400, ptr %row_s12609
  br label %L2198
L2200:
  %ss.mark.held.401 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.401)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Read_Results
  ; [sparrow-postgres.adb:782:4]
; ============================================================
; PROCEDURE Fetch
  ; [sparrow-postgres.adb:829:4]
; ============================================================
; PROCEDURE Try_Flush
  ; [sparrow-postgres.adb:838:4]
; ============================================================
; PROCEDURE Try_Read_Results
  ; [sparrow-postgres.adb:846:4]
; ============================================================
; FUNCTION Last_Failure
  ; [sparrow-postgres.adb:860:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__last_failure_s3270646737(ptr nonnull readonly dereferenceable(643) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12632 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:860:73]
  ; RETURN from Last_Failure
  %t6 = getelementptr i8, ptr %this_s12632, i64 106  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %this_s12632, i64 618  ; field
  %t10 = load i32, ptr %t9  ; .Reason_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 512
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 512
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %t7, %t10
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L2396, label %L2397, !prof !0
L2396:
  br label %L2398
L2398:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; slice bound outside array
  unreachable
L2397:
  %t23 = sub i32 %t7, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t6, i32 %t23  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t7, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.34
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %a.block.bytes = add i64 %t42, 8  ; bounds and elements together
  %a.bounds.44 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.45 = getelementptr i8, ptr %a.bounds.44, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.44, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.45, ptr %a.data, i64 %t42, i1 false)
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %a.data.45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr %a.bounds.44, 1
  ret {ptr, ptr} %fat.47
}


; ============================================================
; FUNCTION Data
  ; [sparrow-postgres.adb:865:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr nonnull readonly nocapture dereferenceable(643) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12634 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:866:7]
  ; RETURN from Data
  ; [sparrow-postgres.adb:866:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12634, i64 29  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %t9 = inttoptr i64 0 to ptr
  %t11 = extractvalue {ptr, ptr} %t8, 0
  %t10 = icmp eq ptr %t11, %t9
  %t12 = zext i1 %t10 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L2402, label %L2403  ; IF expression condition
L2402:
  %t14 = getelementptr [0 x i8], ptr @.str63, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd78, 1
  br label %L2404
L2404:
  br label %L2401
L2403:
  %t18 = getelementptr i8, ptr %this_s12634, i64 29  ; field
  %t19 = getelementptr i8, ptr %t18, i64 0  ; field
  %t20 = load {ptr, ptr}, ptr %t19  ; .Data
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = icmp eq ptr %a.data, null
  br i1 %t27, label %L2405, label %L2406, !prof !0
L2405:
  br label %L2407
L2407:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; access check (null dereference)
  unreachable
L2406:
  %t29 = add i32 0, 1
  %t31 = getelementptr i8, ptr %this_s12634, i64 29  ; field
  %t32 = getelementptr i8, ptr %t31, i64 16  ; field
  %t33 = load i32, ptr %t32  ; .Length
  %t34 = icmp slt i32 %t29, %a1.first
  %t35 = icmp sgt i32 %t29, %a1.last
  %t36 = or i1 %t34, %t35
  %t37 = icmp slt i32 %t33, %a1.first
  %t38 = or i1 %t36, %t37
  %t39 = icmp sgt i32 %t33, %a1.last
  %t40 = or i1 %t38, %t39
  %t41 = icmp sle i32 %t29, %t33
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L2408, label %L2409, !prof !0
L2408:
  br label %L2407  ; slice bound outside array
L2409:
  %t43 = sub i32 %t29, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t43  ; &A (slice'FIRST)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t29, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr.47
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr %a.bounds.slot, 1
  br label %L2410
L2410:
  br label %L2401
L2401:
  %t50 = phi {ptr, ptr} [ %fat, %L2404 ], [ %fat.49, %L2410 ]
  %a.data.51 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = sext i32 %a1.first.54 to i64
  %t58 = sext i32 %a1.last.56 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = mul i64 %t62, 1
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.65 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.66 = getelementptr i8, ptr %a.bounds.65, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.65, ptr %a.bounds.52, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.66, ptr %a.data.51, i64 %t63, i1 false)
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %a.data.66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr %a.bounds.65, 1
  ret {ptr, ptr} %fat.68
}


; ============================================================
; FUNCTION Wire
  ; [sparrow-postgres.adb:868:4]
; ============================================================
define linkonce_odr i64 @sparrow__postgres__wire_s3559285325(ptr nonnull readonly nocapture dereferenceable(8) %p0) inlinehint nounwind uwtable {
entry:
  %item_s12636 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:868:84]
  ; RETURN from Wire
  ; apply Field (type conversion)
  %t6 = load i64, ptr %item_s12636, align 1  ; the result travels in registers
  ret i64 %t6
}


; ============================================================
; FUNCTION Column_Of
  ; [sparrow-postgres.adb:870:4]
; ============================================================
; FUNCTION Column_Name
  ; [sparrow-postgres.adb:888:4]
; ============================================================
; FUNCTION Column_Type
  ; [sparrow-postgres.adb:898:4]
; ============================================================
; FUNCTION Field_At
  ; [sparrow-postgres.adb:916:4]
; ============================================================
; FUNCTION Field_At
  ; [sparrow-postgres.adb:919:4]
; ============================================================
define linkonce_odr i64 @sparrow__postgres__field_at_s2571443234(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, i32 %p2, i32 %p3) {
entry:
  %row_s12658 = alloca i32
  %column_s12659 = alloca i32
  %index_s12660 = alloca i64
  %this_s12656 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12657 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %row_s12658
  store i32 %p3, ptr %column_s12659
  ; [sparrow-postgres.adb:920:7]
  ; CONST Index : i64
  ; apply Long (type conversion)
  %t6 = getelementptr i8, ptr %result_s12657, i64 6  ; field
  %t7 = load i32, ptr %t6  ; .First_Field
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  ; apply Long (type conversion)
  %t9 = load i32, ptr %row_s12658, !range !8
  %t10 = add i32 0, 1
  %t12 = sub nsw i32 %t9, %t10  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  ; apply Long (type conversion)
  %t15 = getelementptr i8, ptr %result_s12657, i64 14  ; field
  %t16 = load i32, ptr %t15  ; .Column_Count
  ; bound check omitted: the operands confine the value to Long
  %t17 = sext i32 %t16 to i64
  %t19 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t13, i64 %t17)
  %t20 = extractvalue {i64, i1} %t19, 0
  %t21 = extractvalue {i64, i1} %t19, 1
  br i1 %t21, label %L2519, label %L2520, !prof !0
L2519:
  br label %L2521
L2521:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; arithmetic overflow
  unreachable
L2520:
  %t24 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t8, i64 %t20)
  %t25 = extractvalue {i64, i1} %t24, 0
  %t26 = extractvalue {i64, i1} %t24, 1
  br i1 %t26, label %L2522, label %L2523, !prof !0
L2522:
  br label %L2521  ; arithmetic overflow
L2523:
  ; apply Long (type conversion)
  %t27 = load i32, ptr %column_s12659, !range !8
  %t28 = add i32 0, 1
  %t30 = sub nsw i32 %t27, %t28  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  %t31 = sext i32 %t30 to i64
  %t33 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t25, i64 %t31)
  %t34 = extractvalue {i64, i1} %t33, 0
  %t35 = extractvalue {i64, i1} %t33, 1
  br i1 %t35, label %L2524, label %L2525, !prof !0
L2524:
  br label %L2521  ; arithmetic overflow
L2525:
  store i64 %t34, ptr %index_s12660
  ; [sparrow-postgres.adb:924:7]
  ; IF statement
  ; -- evaluate condition
  %t37 = getelementptr i8, ptr %this_s12656, i64 50  ; field
  %t38 = load {ptr, ptr}, ptr %t37  ; .Fields
  %t39 = inttoptr i64 0 to ptr
  %t41 = extractvalue {ptr, ptr} %t38, 0
  %t40 = icmp eq ptr %t41, %t39
  %t42 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check2529
Lorelse_check2529:
  br i1 %t43, label %Lorelse_done2528, label %Lorelse_right2527
Lorelse_right2527:
  %t44 = load i32, ptr %row_s12658, !range !8
  %t46 = getelementptr i8, ptr %result_s12657, i64 10  ; field
  %t47 = load i32, ptr %t46  ; .Row_Count
  %t48 = icmp sgt i32 %t44, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Lorelse_merge2530
Lorelse_merge2530:
  br label %Lorelse_done2528
Lorelse_done2528:
  %t51 = phi i1 [ true, %Lorelse_check2529 ], [ %t50, %Lorelse_merge2530 ]
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Lorelse_check2533
Lorelse_check2533:
  br i1 %t53, label %Lorelse_done2532, label %Lorelse_right2531
Lorelse_right2531:
  %t54 = load i32, ptr %column_s12659, !range !8
  %t56 = getelementptr i8, ptr %result_s12657, i64 14  ; field
  %t57 = load i32, ptr %t56  ; .Column_Count
  %t58 = icmp sgt i32 %t54, %t57
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br label %Lorelse_merge2534
Lorelse_merge2534:
  br label %Lorelse_done2532
Lorelse_done2532:
  %t61 = phi i1 [ true, %Lorelse_check2533 ], [ %t60, %Lorelse_merge2534 ]
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Lorelse_check2537
Lorelse_check2537:
  br i1 %t63, label %Lorelse_done2536, label %Lorelse_right2535
Lorelse_right2535:
  %t64 = load i64, ptr %index_s12660
  ; apply Long (type conversion)
  %t66 = getelementptr i8, ptr %this_s12656, i64 66  ; field
  %t67 = load i32, ptr %t66  ; .Field_Count
  ; bound check omitted: the operands confine the value to Long
  %t68 = sext i32 %t67 to i64
  %t69 = icmp sgt i64 %t64, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Lorelse_merge2538
Lorelse_merge2538:
  br label %Lorelse_done2536
Lorelse_done2536:
  %t72 = phi i1 [ true, %Lorelse_check2537 ], [ %t71, %Lorelse_merge2538 ]
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L2539, label %L2540  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2539:
  ; [sparrow-postgres.adb:927:10]
  ; RETURN from Field_At
  ; apply Field (type conversion)
  %t76 = load i64, ptr @sparrow__postgres_wire__null_field, align 1  ; the result travels in registers
  ret i64 %t76
L2540:
  br label %L2526
  ; -- END IF
L2526:
  ; [sparrow-postgres.adb:929:7]
  ; RETURN from Field_At
  %t78 = getelementptr i8, ptr %this_s12656, i64 50  ; field
  %t79 = load {ptr, ptr}, ptr %t78  ; .Fields
  %a.data = extractvalue {ptr, ptr} %t79, 0
  %a.bounds = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t86 = icmp eq ptr %a.data, null
  br i1 %t86, label %L2541, label %L2542, !prof !0
L2541:
  br label %L2521  ; access check (null dereference)
L2542:
  ; apply POSITIVE (type conversion)
  %t87 = load i64, ptr %index_s12660
  %t90 = sext i32 1 to i64
  %t91 = sext i32 2147483647 to i64
  %t92 = icmp sge i64 %t87, %t90
  %t93 = icmp sle i64 %t87, %t91
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L2544, label %L2543, !prof !1
L2543:
  br label %L2521  ; bound check
L2544:
  %t95 = trunc i64 %t87 to i32
  %a.last = sext i32 %t95 to i64
  %t97 = sext i32 %a1.first to i64
  %t98 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t97  ; index - first
  %t100 = sub i64 %t98, %t97
  %t101 = add i64 %t100, 1
  %t102 = icmp slt i64 %t101, 1
  %index.room = select i1 %t102, i64 0, i64 %t101  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L2545, label %L2546, !prof !0
L2545:
  br label %L2521  ; index check failed
L2546:
  %t105 = sext i32 %t95 to i64
  %t106 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t105, %t106  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t109 = load i64, ptr %a.elt.addr, align 1  ; the result travels in registers
  ret i64 %t109
}


; ============================================================
; FUNCTION Text
  ; [sparrow-postgres.adb:933:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__text_s4031647431(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %t9 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2548, label %L2547, !prof !1  ; stack extent probe
L2547:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2548
L2548:
  %this_s12661 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12662 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:934:16]
  ; RETURN from Text
  ; apply Str_UTF8 (type conversion)
  ; apply Text (function)
  ; apply Data (function)
  %t6 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12661)
  ; apply Wire (function)
  %t8 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12662)
  store i64 %t8, ptr %t9, align 8
  %t10 = call {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr} %t6, ptr %t9)
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp sle i32 %a1.first, %a1.last
  %t19 = icmp slt i32 %a1.first, 1
  %t20 = icmp sgt i32 %a1.first, 2147483647
  %t21 = or i1 %t19, %t20  ; low bound outside index subtype
  %t22 = icmp slt i32 %a1.last, 1
  %t23 = icmp sgt i32 %a1.last, 2147483647
  %t24 = or i1 %t22, %t23  ; high bound outside index subtype
  %t25 = or i1 %t21, %t24
  %t26 = and i1 %t18, %t25  ; non-null dim bound outside index subtype
  br i1 %t26, label %L2549, label %L2550, !prof !0
L2549:
  br label %L2551
L2551:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; array bound outside target index subtype
  unreachable
L2550:
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = sext i32 %a1.first.31 to i64
  %t35 = sext i32 %a1.last.33 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = mul i64 %t39, 1
  %a.block.bytes = add i64 %t40, 8  ; bounds and elements together
  %a.bounds.42 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.43 = getelementptr i8, ptr %a.bounds.42, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.42, ptr %a.bounds.29, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.43, ptr %a.data, i64 %t40, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.43, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.42, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-postgres.adb:936:4]
; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-postgres.adb:938:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-postgres.adb:941:4]
; ============================================================
; FUNCTION Float_Value
  ; [sparrow-postgres.adb:944:4]
; ============================================================
; FUNCTION Timestamp_Value
  ; [sparrow-postgres.adb:947:4]
; ============================================================
; FUNCTION Element_Count
  ; [sparrow-postgres.adb:957:4]
; ============================================================
; FUNCTION Element
  ; [sparrow-postgres.adb:960:4]

; ============================================================
; FUNCTION Version_Image
  ; [sparrow-postgres.adb:968:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__postgres__version_image_s3081330594(i32 %p0) inlinehint {
entry:
  %version_s12681 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2578, label %L2577, !prof !1  ; stack extent probe
L2577:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2578
L2578:
  store i32 %p0, ptr %version_s12681
  ; [sparrow-postgres.adb:970:7]
  ; RETURN from Version_Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %version_s12681
  %t6 = add i32 0, 10000
  %t7 = sdiv i32 %t5, %t6
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  %t10 = getelementptr [1 x i8], ptr @.str65, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd80, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t13 = load i32, ptr %version_s12681
  %t14 = add i32 0, 10000
  %t16 = ashr i32 %t13, 31  ; all ones when the dividend is negative
  %t17 = xor i32 %t13, %t16  ; reflect a negative dividend
  %t18 = udiv i32 %t17, 10000
  %t19 = xor i32 %t18, %t16  ; floor quotient
  %t20 = mul i32 %t19, 10000
  %t15 = sub i32 %t13, %t20
  ; bound check omitted: the operands confine the value to Long
  %t21 = sext i32 %t15 to i64
  %t22 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t21)
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %a.data.34 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %a.data.40 = extractvalue {ptr, ptr} %t22, 0
  %t41 = sext i32 %a1.first to i64
  %t42 = sext i32 %a1.last to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = sext i32 %a1.first.31 to i64
  %t48 = sext i32 %a1.last.33 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = add i64 %t46, %t52
  %t54 = sext i32 %a1.first.37 to i64
  %t55 = sext i32 %a1.last.39 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 %t53, %t59
  %t61 = icmp eq i64 %t46, 0
  %t62 = select i1 %t61, i32 %a1.first.31, i32 %a1.first  ; result low (null-left → right's low)
  %t63 = icmp eq i64 %t53, 0
  %t64 = select i1 %t63, i32 %a1.first.37, i32 %t62  ; result low (null-left → right's low)
  %t65 = sext i32 %t64 to i64
  %t66 = add i64 %t65, %t60
  %t67 = sub i64 %t66, 1  ; low + total_len - 1
  %t68 = sext i32 %a1.last.39 to i64
  %t69 = select i1 %t63, i64 %t68, i64 %t67  ; result high (null-left → right's high)
  %t70 = icmp ne i64 %t60, 0
  %t72 = sext i32 2147483647 to i64
  %t73 = icmp sgt i64 %t69, %t72
  %t74 = and i1 %t73, %t70  ; upper-bound check (non-null result)
  br i1 %t74, label %L2579, label %L2580, !prof !0
L2579:
  br label %L2581
L2581:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; catenation result upper bound exceeds index subtype
  unreachable
L2580:
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.77 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.78 = getelementptr i8, ptr %a.bounds.77, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.78, ptr %a.data, i64 %t46, i1 false)
  %t79 = getelementptr i8, ptr %a.data.78, i64 %t46
  call void @llvm.memcpy.p0.p0.i64(ptr %t79, ptr %a.data.34, i64 %t52, i1 false)
  %t80 = add i64 %t46, %t52  ; past operand 2
  %t81 = getelementptr i8, ptr %a.data.78, i64 %t80
  call void @llvm.memcpy.p0.p0.i64(ptr %t81, ptr %a.data.40, i64 %t59, i1 false)
  %t82 = trunc i64 %t69 to i32
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  store i32 %t64, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  store i32 %t82, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %a.data.78, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.77, 1
  ret {ptr, ptr} %fat.86
}


; Package body elaboration
define linkonce_odr void @sparrow__postgres___elab() {
entry:
  %t7 = alloca [1 x i32]  ; array aggregate
  %ss.mark = alloca { ptr, i64, i64 }
  %sparrow__postgres__line_s12682 = alloca {ptr, ptr}
  %t335 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2583, label %L2582, !prof !1  ; stack extent probe
L2582:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2583
L2583:
  ; elaborate No_Parameters
  %t6 = getelementptr i8, ptr @sparrow__postgres__no_parameters, i64 0
  %t8 = add i32 0, 0
  %t11 = icmp uge i32 %t8, 0
  %t12 = icmp ule i32 %t8, 4294967295
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L2585, label %L2584, !prof !1
L2584:
  br label %L2586
L2586:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L2585:
  %t15 = getelementptr i32, ptr %t7, i32 0
  store i32 %t8, ptr %t15
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t7, i64 0, i1 false)
  ; elaborate No_State
  %t18 = getelementptr i8, ptr @sparrow__postgres__no_state, i64 0
  %t19 = getelementptr [5 x i8], ptr @.str66, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd81, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t25 = sext i32 1 to i64
  %t26 = sext i32 5 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first.43 to i64
  %t47 = sext i32 %a1.last.45 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = sext i32 1 to i64
  %t53 = sext i32 5 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = icmp ne i64 %t51, 0
  %t59 = icmp ne i64 %t30, 0
  %t60 = or i1 %t58, %t59
  %t61 = icmp ne i64 %t41, %t57
  %t62 = and i1 %t61, %t60
  br i1 %t62, label %L2587, label %L2588, !prof !0
L2587:
  br label %L2586  ; length check failed
L2588:
  call void @llvm.memmove.p0.p0.i64(ptr %t18, ptr %a.data, i64 5, i1 false)
  ; elaborate Unique_Violation
  %t65 = getelementptr i8, ptr @sparrow__postgres__unique_violation, i64 0
  %t66 = getelementptr [5 x i8], ptr @.str67, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd82, 1
  %a.data.69 = extractvalue {ptr, ptr} %fat.68, 0
  %t72 = sext i32 1 to i64
  %t73 = sext i32 5 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.68, 1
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
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = sext i32 1 to i64
  %t100 = sext i32 5 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = icmp ne i64 %t98, 0
  %t106 = icmp ne i64 %t77, 0
  %t107 = or i1 %t105, %t106
  %t108 = icmp ne i64 %t88, %t104
  %t109 = and i1 %t108, %t107
  br i1 %t109, label %L2589, label %L2590, !prof !0
L2589:
  br label %L2586  ; length check failed
L2590:
  call void @llvm.memmove.p0.p0.i64(ptr %t65, ptr %a.data.69, i64 5, i1 false)
  ; elaborate Foreign_Key_Violation
  %t112 = getelementptr i8, ptr @sparrow__postgres__foreign_key_violation, i64 0
  %t113 = getelementptr [5 x i8], ptr @.str68, i64 0, i64 0
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr @.bnd83, 1
  %a.data.116 = extractvalue {ptr, ptr} %fat.115, 0
  %t119 = sext i32 1 to i64
  %t120 = sext i32 5 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %a.bounds.125 = extractvalue {ptr, ptr} %fat.115, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = sext i32 %a1.first.127 to i64
  %t131 = sext i32 %a1.last.129 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = sext i32 %a1.first.137 to i64
  %t141 = sext i32 %a1.last.139 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = sext i32 1 to i64
  %t147 = sext i32 5 to i64
  %t148 = sub i64 %t147, %t146
  %t149 = add i64 %t148, 1
  %t150 = icmp sgt i64 %t146, %t147
  %t151 = select i1 %t150, i64 0, i64 %t149
  %t152 = icmp ne i64 %t145, 0
  %t153 = icmp ne i64 %t124, 0
  %t154 = or i1 %t152, %t153
  %t155 = icmp ne i64 %t135, %t151
  %t156 = and i1 %t155, %t154
  br i1 %t156, label %L2591, label %L2592, !prof !0
L2591:
  br label %L2586  ; length check failed
L2592:
  call void @llvm.memmove.p0.p0.i64(ptr %t112, ptr %a.data.116, i64 5, i1 false)
  ; elaborate Not_Null_Violation
  %t159 = getelementptr i8, ptr @sparrow__postgres__not_null_violation, i64 0
  %t160 = getelementptr [5 x i8], ptr @.str69, i64 0, i64 0
  %fat.data.161 = insertvalue {ptr, ptr} undef, ptr %t160, 0
  %fat.162 = insertvalue {ptr, ptr} %fat.data.161, ptr @.bnd84, 1
  %a.data.163 = extractvalue {ptr, ptr} %fat.162, 0
  %t166 = sext i32 1 to i64
  %t167 = sext i32 5 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %a.bounds.172 = extractvalue {ptr, ptr} %fat.162, 1
  %a1.first.addr.173 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.174 = load i32, ptr %a1.first.addr.173
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.176 = load i32, ptr %a1.last.addr.175
  %t177 = sext i32 %a1.first.174 to i64
  %t178 = sext i32 %a1.last.176 to i64
  %t179 = sub i64 %t178, %t177
  %t180 = add i64 %t179, 1
  %t181 = icmp sgt i64 %t177, %t178
  %t182 = select i1 %t181, i64 0, i64 %t180
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %t187 = sext i32 %a1.first.184 to i64
  %t188 = sext i32 %a1.last.186 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = sext i32 1 to i64
  %t194 = sext i32 5 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = icmp ne i64 %t192, 0
  %t200 = icmp ne i64 %t171, 0
  %t201 = or i1 %t199, %t200
  %t202 = icmp ne i64 %t182, %t198
  %t203 = and i1 %t202, %t201
  br i1 %t203, label %L2593, label %L2594, !prof !0
L2593:
  br label %L2586  ; length check failed
L2594:
  call void @llvm.memmove.p0.p0.i64(ptr %t159, ptr %a.data.163, i64 5, i1 false)
  ; elaborate Check_Violation
  %t206 = getelementptr i8, ptr @sparrow__postgres__check_violation, i64 0
  %t207 = getelementptr [5 x i8], ptr @.str70, i64 0, i64 0
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr @.bnd85, 1
  %a.data.210 = extractvalue {ptr, ptr} %fat.209, 0
  %t213 = sext i32 1 to i64
  %t214 = sext i32 5 to i64
  %t215 = sub i64 %t214, %t213
  %t216 = add i64 %t215, 1
  %t217 = icmp sgt i64 %t213, %t214
  %t218 = select i1 %t217, i64 0, i64 %t216
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.209, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = sext i32 %a1.first.221 to i64
  %t225 = sext i32 %a1.last.223 to i64
  %t226 = sub i64 %t225, %t224
  %t227 = add i64 %t226, 1
  %t228 = icmp sgt i64 %t224, %t225
  %t229 = select i1 %t228, i64 0, i64 %t227
  %a1.first.addr.230 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.231 = load i32, ptr %a1.first.addr.230
  %a1.last.addr.232 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.233 = load i32, ptr %a1.last.addr.232
  %t234 = sext i32 %a1.first.231 to i64
  %t235 = sext i32 %a1.last.233 to i64
  %t236 = sub i64 %t235, %t234
  %t237 = add i64 %t236, 1
  %t238 = icmp sgt i64 %t234, %t235
  %t239 = select i1 %t238, i64 0, i64 %t237
  %t240 = sext i32 1 to i64
  %t241 = sext i32 5 to i64
  %t242 = sub i64 %t241, %t240
  %t243 = add i64 %t242, 1
  %t244 = icmp sgt i64 %t240, %t241
  %t245 = select i1 %t244, i64 0, i64 %t243
  %t246 = icmp ne i64 %t239, 0
  %t247 = icmp ne i64 %t218, 0
  %t248 = or i1 %t246, %t247
  %t249 = icmp ne i64 %t229, %t245
  %t250 = and i1 %t249, %t248
  br i1 %t250, label %L2595, label %L2596, !prof !0
L2595:
  br label %L2586  ; length check failed
L2596:
  call void @llvm.memmove.p0.p0.i64(ptr %t206, ptr %a.data.210, i64 5, i1 false)
  ; elaborate Serialization_Failure
  %t253 = getelementptr i8, ptr @sparrow__postgres__serialization_failure, i64 0
  %t254 = getelementptr [5 x i8], ptr @.str71, i64 0, i64 0
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %t254, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr @.bnd86, 1
  %a.data.257 = extractvalue {ptr, ptr} %fat.256, 0
  %t260 = sext i32 1 to i64
  %t261 = sext i32 5 to i64
  %t262 = sub i64 %t261, %t260
  %t263 = add i64 %t262, 1
  %t264 = icmp sgt i64 %t260, %t261
  %t265 = select i1 %t264, i64 0, i64 %t263
  %a.bounds.266 = extractvalue {ptr, ptr} %fat.256, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %t271 = sext i32 %a1.first.268 to i64
  %t272 = sext i32 %a1.last.270 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %a1.first.addr.277 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.278 = load i32, ptr %a1.first.addr.277
  %a1.last.addr.279 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.280 = load i32, ptr %a1.last.addr.279
  %t281 = sext i32 %a1.first.278 to i64
  %t282 = sext i32 %a1.last.280 to i64
  %t283 = sub i64 %t282, %t281
  %t284 = add i64 %t283, 1
  %t285 = icmp sgt i64 %t281, %t282
  %t286 = select i1 %t285, i64 0, i64 %t284
  %t287 = sext i32 1 to i64
  %t288 = sext i32 5 to i64
  %t289 = sub i64 %t288, %t287
  %t290 = add i64 %t289, 1
  %t291 = icmp sgt i64 %t287, %t288
  %t292 = select i1 %t291, i64 0, i64 %t290
  %t293 = icmp ne i64 %t286, 0
  %t294 = icmp ne i64 %t265, 0
  %t295 = or i1 %t293, %t294
  %t296 = icmp ne i64 %t276, %t292
  %t297 = and i1 %t296, %t295
  br i1 %t297, label %L2597, label %L2598, !prof !0
L2597:
  br label %L2586  ; length check failed
L2598:
  call void @llvm.memmove.p0.p0.i64(ptr %t253, ptr %a.data.257, i64 5, i1 false)
  store i1 true, ptr @sparrow__postgres__is_null_s2207201480.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__postgres__is_connected_s2166706520.elab  ; Is_Connected body elaborated
  ; elaborate Execute_Command
  %t299 = add i8 0, 69
  store i8 %t299, ptr @sparrow__postgres__execute_command
  ; elaborate Sync_Command
  %t300 = add i8 0, 83
  store i8 %t300, ptr @sparrow__postgres__sync_command
  store i1 true, ptr @sparrow__postgres__connect_s2398935535.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__postgres__disconnect_s2757904373.elab  ; Disconnect body elaborated
  store i1 true, ptr @sparrow__postgres__prepare_s2780895088.elab  ; Prepare body elaborated
  store i1 true, ptr @sparrow__postgres__prepare_s3636318809.elab  ; Prepare body elaborated
  store i1 true, ptr @sparrow__postgres__run_script_s4263024952.elab  ; Run_Script body elaborated
  store i1 true, ptr @sparrow__postgres__bind_s2780895088.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2259749591.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_bytes_s2398935535.elab  ; Add_Bytes body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2155834782.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2420718606.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s4004566477.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_timestamp_s3285856434.elab  ; Add_Timestamp body elaborated
  store i1 true, ptr @sparrow__postgres__add_null_s2757904373.elab  ; Add_Null body elaborated
  store i1 true, ptr @sparrow__postgres__begin_array_s2430196439.elab  ; Begin_Array body elaborated
  store i1 true, ptr @sparrow__postgres__add_element_s2259749591.elab  ; Add_Element body elaborated
  store i1 true, ptr @sparrow__postgres__add_element_s2155834782.elab  ; Add_Element body elaborated
  store i1 true, ptr @sparrow__postgres__end_array_s2757904373.elab  ; End_Array body elaborated
  store i1 true, ptr @sparrow__postgres__execute_s2757904373.elab  ; Execute body elaborated
  store i1 true, ptr @sparrow__postgres__sync_s2757904373.elab  ; Sync body elaborated
  store i1 true, ptr @sparrow__postgres__discard_unsent_s2757904373.elab  ; Discard_Unsent body elaborated
  store i1 true, ptr @sparrow__postgres__flush_s2757904373.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__postgres__take_rows_s2252769884.elab  ; Take_Rows body elaborated
  store i1 true, ptr @sparrow__postgres__read_results_s2329365893.elab  ; Read_Results body elaborated
  store i1 true, ptr @sparrow__postgres__fetch_s3370847276.elab  ; Fetch body elaborated
  store i1 true, ptr @sparrow__postgres__try_flush_s2420718606.elab  ; Try_Flush body elaborated
  store i1 true, ptr @sparrow__postgres__try_read_results_s2409671110.elab  ; Try_Read_Results body elaborated
  store i1 true, ptr @sparrow__postgres__last_failure_s3270646737.elab  ; Last_Failure body elaborated
  store i1 true, ptr @sparrow__postgres__column_of_s2675760035.elab  ; Column_Of body elaborated
  store i1 true, ptr @sparrow__postgres__column_name_s3643099979.elab  ; Column_Name body elaborated
  store i1 true, ptr @sparrow__postgres__column_type_s2821901784.elab  ; Column_Type body elaborated
  store i1 true, ptr @sparrow__postgres__field_at_s2300245703.elab  ; Field_At body elaborated
  store i1 true, ptr @sparrow__postgres__field_at_s2571443234.elab  ; Field_At body elaborated
  store i1 true, ptr @sparrow__postgres__text_s4031647431.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__postgres__bytes_s2699256703.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__postgres__integer_value_s4105181870.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__postgres__boolean_value_s3038736030.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__postgres__float_value_s2917884477.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__postgres__timestamp_value_s2257032930.elab  ; Timestamp_Value body elaborated
  store i1 true, ptr @sparrow__postgres__element_count_s2312990496.elab  ; Element_Count body elaborated
  store i1 true, ptr @sparrow__postgres__element_s2690708530.elab  ; Element body elaborated
  ; [sparrow-postgres.adb:973:4]
  ; IF statement
  ; -- evaluate condition
  %t301 = call i32 @sparrow__postgres__pqlibversion_s3548187960()
  %t303 = icmp slt i32 %t301, 160000
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L2600, label %L2601  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L2600:
  ; [sparrow-postgres.adb:974:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:975:10]
  ; CONST Line : {ptr, ptr}
  %t308 = getelementptr [72 x i8], ptr @.str72, i64 0, i64 0
  %fat.data.309 = insertvalue {ptr, ptr} undef, ptr %t308, 0
  %fat.310 = insertvalue {ptr, ptr} %fat.data.309, ptr @.bnd87, 1
  ; apply Version_Image (function)
  %t311 = call i32 @sparrow__postgres__pqlibversion_s3548187960()
  %t312 = call {ptr, ptr} @sparrow__postgres__version_image_s3081330594(i32 %t311)
  %t313 = getelementptr [88 x i8], ptr @.str73, i64 0, i64 0
  %fat.data.314 = insertvalue {ptr, ptr} undef, ptr %t313, 0
  %fat.315 = insertvalue {ptr, ptr} %fat.data.314, ptr @.bnd88, 1
  %a.bounds.317 = extractvalue {ptr, ptr} %fat.310, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %a.data.322 = extractvalue {ptr, ptr} %fat.310, 0
  %a.bounds.323 = extractvalue {ptr, ptr} %t312, 1
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.323, i32 0
  %a1.first.325 = load i32, ptr %a1.first.addr.324
  %a1.last.addr.326 = getelementptr inbounds i32, ptr %a.bounds.323, i32 1
  %a1.last.327 = load i32, ptr %a1.last.addr.326
  %a.data.328 = extractvalue {ptr, ptr} %t312, 0
  %a.bounds.329 = extractvalue {ptr, ptr} %fat.315, 1
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.329, i32 0
  %a1.first.331 = load i32, ptr %a1.first.addr.330
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.329, i32 1
  %a1.last.333 = load i32, ptr %a1.last.addr.332
  %a.data.334 = extractvalue {ptr, ptr} %fat.315, 0
  store i8 10, ptr %t335
  %fat.data.336 = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat.337 = insertvalue {ptr, ptr} %fat.data.336, ptr @.bnd89, 1
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.337, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %a.data.343 = extractvalue {ptr, ptr} %fat.337, 0
  %t344 = sext i32 %a1.first.319 to i64
  %t345 = sext i32 %a1.last.321 to i64
  %t346 = sub i64 %t345, %t344
  %t347 = add i64 %t346, 1
  %t348 = icmp sgt i64 %t344, %t345
  %t349 = select i1 %t348, i64 0, i64 %t347
  %t350 = sext i32 %a1.first.325 to i64
  %t351 = sext i32 %a1.last.327 to i64
  %t352 = sub i64 %t351, %t350
  %t353 = add i64 %t352, 1
  %t354 = icmp sgt i64 %t350, %t351
  %t355 = select i1 %t354, i64 0, i64 %t353
  %t356 = add i64 %t349, %t355
  %t357 = sext i32 %a1.first.331 to i64
  %t358 = sext i32 %a1.last.333 to i64
  %t359 = sub i64 %t358, %t357
  %t360 = add i64 %t359, 1
  %t361 = icmp sgt i64 %t357, %t358
  %t362 = select i1 %t361, i64 0, i64 %t360
  %t363 = add i64 %t356, %t362
  %t364 = sext i32 %a1.first.340 to i64
  %t365 = sext i32 %a1.last.342 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = add i64 %t363, %t369
  %t371 = icmp eq i64 %t349, 0
  %t372 = select i1 %t371, i32 %a1.first.325, i32 %a1.first.319  ; result low (null-left → right's low)
  %t373 = icmp eq i64 %t356, 0
  %t374 = select i1 %t373, i32 %a1.first.331, i32 %t372  ; result low (null-left → right's low)
  %t375 = icmp eq i64 %t363, 0
  %t376 = select i1 %t375, i32 %a1.first.340, i32 %t374  ; result low (null-left → right's low)
  %t377 = sext i32 %t376 to i64
  %t378 = add i64 %t377, %t370
  %t379 = sub i64 %t378, 1  ; low + total_len - 1
  %t380 = sext i32 %a1.last.342 to i64
  %t381 = select i1 %t375, i64 %t380, i64 %t379  ; result high (null-left → right's high)
  %t382 = icmp ne i64 %t370, 0
  %t384 = sext i32 2147483647 to i64
  %t385 = icmp sgt i64 %t381, %t384
  %t386 = and i1 %t385, %t382  ; upper-bound check (non-null result)
  br i1 %t386, label %L2602, label %L2603, !prof !0
L2602:
  br label %L2586  ; catenation result upper bound exceeds index subtype
L2603:
  %a.block.bytes = add i64 %t370, 8  ; bounds and elements together
  %stack.now.388 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.389 = ptrtoint ptr %stack.now.388 to i64
  %frame.reaches = sub i64 %stack.now.addr.389, %a.block.bytes  ; where this frame reaches
  %stack.floor.391 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.392 = icmp ugt i64 %frame.reaches, %stack.floor.391
  br i1 %stack.fits.392, label %L2605, label %L2604, !prof !1  ; stack extent probe
L2604:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L2605
L2605:
  %t393 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t393)
  %a.data.394 = getelementptr i8, ptr %t393, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.394, ptr %a.data.322, i64 %t349, i1 false)
  %t395 = getelementptr i8, ptr %a.data.394, i64 %t349
  call void @llvm.memcpy.p0.p0.i64(ptr %t395, ptr %a.data.328, i64 %t355, i1 false)
  %t396 = add i64 %t349, %t355  ; past operand 2
  %t397 = getelementptr i8, ptr %a.data.394, i64 %t396
  call void @llvm.memcpy.p0.p0.i64(ptr %t397, ptr %a.data.334, i64 %t362, i1 false)
  %t398 = add i64 %t396, %t362  ; past operand 3
  %t399 = getelementptr i8, ptr %a.data.394, i64 %t398
  call void @llvm.memcpy.p0.p0.i64(ptr %t399, ptr %a.data.343, i64 %t369, i1 false)
  %t400 = trunc i64 %t381 to i32
  %a1.first.addr.401 = getelementptr inbounds i32, ptr %t393, i32 0
  store i32 %t376, ptr %a1.first.addr.401
  %a1.last.addr.402 = getelementptr inbounds i32, ptr %t393, i32 1
  store i32 %t400, ptr %a1.last.addr.402
  %fat.data.403 = insertvalue {ptr, ptr} undef, ptr %a.data.394, 0
  %fat.404 = insertvalue {ptr, ptr} %fat.data.403, ptr %t393, 1
  store {ptr, ptr} %fat.404, ptr %sparrow__postgres__line_s12682  ; the object IS the result
  ; [sparrow-postgres.adb:980:10]
  ; CALL Write_Error
  ; apply Write_Error (procedure)
  %t405 = load {ptr, ptr}, ptr %sparrow__postgres__line_s12682
  call void @sparrow__os__write_error_s2428157781({ptr, ptr} %t405)
  ; [sparrow-postgres.adb:981:10]
  ; CALL Quit
  ; apply Quit (procedure)
  %t406 = add i32 0, 1
  call void @sparrow__os__quit_s2701081346(i32 %t406)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L2599
L2601:
  br label %L2599
  ; -- END IF
L2599:
  store i1 true, ptr @sparrow__postgres.elab  ; Postgres body elaborated
  ret void
}


; String constants
@sparrow__postgres.elab = linkonce_odr global i1 false
@sparrow__postgres__connect_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__disconnect_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__is_connected_s2166706520.elab = linkonce_odr global i1 false
@sparrow__postgres__prepare_s2780895088.elab = linkonce_odr global i1 false
@sparrow__postgres__prepare_s3636318809.elab = linkonce_odr global i1 false
@sparrow__postgres__run_script_s4263024952.elab = linkonce_odr global i1 false
@sparrow__postgres__bind_s2780895088.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2259749591.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2155834782.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2420718606.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s4004566477.elab = linkonce_odr global i1 false
@sparrow__postgres__add_bytes_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__add_timestamp_s3285856434.elab = linkonce_odr global i1 false
@sparrow__postgres__add_null_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__begin_array_s2430196439.elab = linkonce_odr global i1 false
@sparrow__postgres__add_element_s2259749591.elab = linkonce_odr global i1 false
@sparrow__postgres__add_element_s2155834782.elab = linkonce_odr global i1 false
@sparrow__postgres__end_array_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__execute_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__sync_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__flush_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__discard_unsent_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__read_results_s2329365893.elab = linkonce_odr global i1 false
@sparrow__postgres__fetch_s3370847276.elab = linkonce_odr global i1 false
@sparrow__postgres__try_flush_s2420718606.elab = linkonce_odr global i1 false
@sparrow__postgres__try_read_results_s2409671110.elab = linkonce_odr global i1 false
@sparrow__postgres__last_failure_s3270646737.elab = linkonce_odr global i1 false
@sparrow__postgres__field_at_s2571443234.elab = linkonce_odr global i1 false
@sparrow__postgres__column_of_s2675760035.elab = linkonce_odr global i1 false
@sparrow__postgres__column_name_s3643099979.elab = linkonce_odr global i1 false
@sparrow__postgres__column_type_s2821901784.elab = linkonce_odr global i1 false
@sparrow__postgres__field_at_s2300245703.elab = linkonce_odr global i1 false
@sparrow__postgres__is_null_s2207201480.elab = linkonce_odr global i1 false
@sparrow__postgres__text_s4031647431.elab = linkonce_odr global i1 false
@sparrow__postgres__bytes_s2699256703.elab = linkonce_odr global i1 false
@sparrow__postgres__integer_value_s4105181870.elab = linkonce_odr global i1 false
@sparrow__postgres__boolean_value_s3038736030.elab = linkonce_odr global i1 false
@sparrow__postgres__float_value_s2917884477.elab = linkonce_odr global i1 false
@sparrow__postgres__timestamp_value_s2257032930.elab = linkonce_odr global i1 false
@sparrow__postgres__element_count_s2312990496.elab = linkonce_odr global i1 false
@sparrow__postgres__element_s2690708530.elab = linkonce_odr global i1 false
@.str20 = private unnamed_addr constant [3 x i8] c"...", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@__ada_pool.sparrow__postgres__field_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__postgres__field_array_access
@.str37 = private unnamed_addr constant [13 x i8] c"not connected", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@sparrow__postgres__take_rows_s2252769884.elab = linkonce_odr global i1 false
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [22 x i8] c"the script holds a NUL", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [10 x i8] c"run script", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd71 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd72 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd73 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd74 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd75 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd78 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd80 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str66 = private unnamed_addr constant [5 x i8] c"     ", align 2
@.bnd81 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str67 = private unnamed_addr constant [5 x i8] c"23505", align 2
@.bnd82 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [5 x i8] c"23503", align 2
@.bnd83 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str69 = private unnamed_addr constant [5 x i8] c"23502", align 2
@.bnd84 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str70 = private unnamed_addr constant [5 x i8] c"23514", align 2
@.bnd85 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str71 = private unnamed_addr constant [5 x i8] c"40001", align 2
@.bnd86 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str72 = private unnamed_addr constant [72 x i8] c"sparrow: Sparrow needs libpq 16 or later, and this program loaded libpq ", align 2
@.bnd87 = private unnamed_addr constant [2 x i32] [i32 1, i32 72]  ; static bounds for 1 dims
@.str73 = private unnamed_addr constant [88 x i8] c". Install or update the system's PostgreSQL client library (libpq), then start it again.", align 2
@.bnd88 = private unnamed_addr constant [2 x i32] [i32 1, i32 88]  ; static bounds for 1 dims
@.bnd89 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


declare void @sparrow__migrations__check_order_s2291904442({ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__migrations__version_s3971421031(ptr nonnull readonly dereferenceable(20))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__migrations__sql_s3075684652(ptr nonnull readonly dereferenceable(20))  ; SEPARATE-boundary callee
@sparrow__migrations__no_steps = external global [1 x i8]  ; SEPARATE-boundary data
declare i8 @sparrow__buffers__valid_s2718500060(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
!11 = !{i8 0, i8 -128}
!12 = !{i32 0, i32 65536}
