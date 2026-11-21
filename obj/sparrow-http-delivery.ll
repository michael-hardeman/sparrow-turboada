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
declare i64 @syscall (i64, ...)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
; online cores as __ada_tasking_init found them, 0 where the host
; does not say; spun task threads, raised once a thread is running
; and lowered by whichever join claims its identifier.  Both are
; advice to __ada_spin_budget and nothing reads them for a decision
; that has to be right, so a stale read only mistunes one spin.
@__ada_spin_cores = linkonce_odr global i32 0
@__ada_task_threads = linkonce_odr global i32 0
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
define linkonce_odr i64 @__ada_rt_now_us() nounwind willreturn {
  %ts = alloca [16 x i8], align 8
  %_r = call i32 @clock_gettime(i32 0, ptr %ts)
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  %sec = load i64, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  %ns = load i64, ptr %nsp
  %s_us = mul i64 %sec, 1000000
  %ns_us = sdiv i64 %ns, 1000
  %us = add i64 %s_us, %ns_us
  ret i64 %us
}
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
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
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

; sized for the largest host pthread objects (macOS: mutex 64, cond 48);
; zeroed storage is not a valid mutex or condition everywhere, so main
; initialises them through __ada_tasking_init before elaboration
@__rv_mutex = linkonce_odr global [64 x i8] zeroinitializer, align 8
define linkonce_odr void @__ada_rt_lock() {
entry:
  %rc_fast = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_fast = icmp eq i32 %rc_fast, 0
  br i1 %got_fast, label %out, label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ]
  call void @__ada_cpu_relax()
  %rc_spun = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_spun = icmp eq i32 %rc_spun, 0
  br i1 %got_spun, label %out, label %more
more:
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, 48
  br i1 %keep, label %again, label %block
again:
  br label %spin
block:
  %_l = call i32 @pthread_mutex_lock(ptr @__rv_mutex)
  br label %out
out:
  ret void
}
define linkonce_odr void @__ada_rt_unlock() {
  %_u = call i32 @pthread_mutex_unlock(ptr @__rv_mutex)
  ret void
}
; FUTEX_WAIT_BITSET (9) private (128) on the realtime clock (256),
; so the deadline is the absolute one __ada_rt_now_us reads, and
; FUTEX_WAKE (1) private wakes every bit set
; the one park in the runtime: spin while the word still reads
; %expected, then sleep on it until it changes or the absolute
; deadline passes; the spin is spent once, so a wait
; that has parked goes straight back to sleep on a spurious wake
define linkonce_odr i32 @__ada_wait_word(ptr %w, i32 %expected, ptr %parked, i32 %budget, i64 %deadline) {
entry:
  %ts = alloca [16 x i8], align 8
  br label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ %budget, %leave ]
  %v = load atomic i32, ptr %w acquire, align 4
  %done = icmp ne i32 %v, %expected
  br i1 %done, label %out, label %pause
pause:
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, %budget
  br i1 %more, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %spin
park:
  %now = call i64 @__ada_rt_now_us()
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %past = icmp sge i64 %now, %deadline
  br i1 %past, label %expired, label %arm
arm:
  %_up = atomicrmw add ptr %parked, i32 1 seq_cst
  %recheck = load atomic i32, ptr %w seq_cst, align 4
  %moved = icmp ne i32 %recheck, %expected
  br i1 %moved, label %leave, label %sleep
sleep:
  br i1 %timed, label %clocked, label %wait
clocked:
  %sec = sdiv i64 %deadline, 1000000
  %rem = srem i64 %deadline, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %wait
wait:
  %tsp = phi ptr [ %ts, %clocked ], [ null, %sleep ]
  %exp64 = sext i32 %expected to i64
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 393, i64 %exp64, ptr %tsp, ptr null, i64 4294967295)
  br label %leave
leave:
  %_down = atomicrmw sub ptr %parked, i32 1 seq_cst
  br label %spin
out:
  ret i32 0
expired:
  ret i32 1
}

; the fence orders the caller's store of the word before the read of
; the parked count, so no caller has to store it seq_cst itself
define linkonce_odr void @__ada_wake_word(ptr %w, ptr %parked) {
entry:
  fence seq_cst
  %asleep = load atomic i32, ptr %parked seq_cst, align 4
  %any = icmp ne i32 %asleep, 0
  br i1 %any, label %rouse, label %out
rouse:
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 129, i64 2147483647, ptr null)
  br label %out
out:
  ret void
}

; entered with the runtime lock held, which is why it may take the
; task's: that order is the one every path in the runtime keeps
define linkonce_odr void @__ada_release_callers(ptr %tcb) {
entry:
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %qhp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %svp = getelementptr i8, ptr %tcb, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tcb)
  br label %qloop
qloop:
  %q = load ptr, ptr %qhp
  %qend = icmp eq ptr %q, null
  br i1 %qend, label %sloop, label %qrel
qrel:
  %qnxp = getelementptr i8, ptr %q, i64 32  ; Rendezvous_Record.NEXT
  %qnx = load ptr, ptr %qnxp
  store atomic ptr %qnx, ptr %qhp monotonic, align 8
  %qep = getelementptr i8, ptr %q, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %qep
  %qcp = getelementptr i8, ptr %q, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %qwp = getelementptr i8, ptr %q, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %qcp seq_cst, align 4
  call void @__ada_wake_word(ptr %qcp, ptr %qwp)
  br label %qloop
sloop:
  %s = load ptr, ptr %svp
  %send = icmp eq ptr %s, null
  br i1 %send, label %done, label %srel
srel:
  %snxp = getelementptr i8, ptr %s, i64 32  ; Rendezvous_Record.NEXT
  %snx = load ptr, ptr %snxp
  store ptr %snx, ptr %svp
  %sep = getelementptr i8, ptr %s, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %sep
  %scp = getelementptr i8, ptr %s, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %swp = getelementptr i8, ptr %s, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %scp seq_cst, align 4
  call void @__ada_wake_word(ptr %scp, ptr %swp)
  br label %sloop
done:
  call void @__ada_task_unlock(ptr %tcb)
  ret void
}

; completion (RM 9.4): the task accepts no more calls, so every caller
; queued or served is released with TASKING_ERROR, and whoever waits
; on this block's word -- an activator, a caller awaiting its
; teardown, a dependent at a terminate alternative -- is told.  Run
; under the runtime lock
define linkonce_odr void @__ada_task_complete(ptr %tcb, i8 %terminated) {
entry:
  %cp = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  store i8 1, ptr %cp
  %dead = icmp ne i8 %terminated, 0
  br i1 %dead, label %mark, label %release
mark:
  %tp = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  store atomic i8 1, ptr %tp release, align 1
  br label %release
release:
  call void @__ada_release_callers(ptr %tcb)
  call void @__ada_task_signal(ptr %tcb)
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

define linkonce_odr void @__ada_reraise() uwtable noinline cold {
  %exc = call i64 @__ada_current_exception()
  %detail = load ptr, ptr @__reported_detail
  store ptr %detail, ptr @__pending_detail
  tail call void @__ada_raise(i64 %exc)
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
define linkonce_odr i64 @__ada_current_exception() nounwind willreturn {
  %idp = load ptr, ptr @__current_exception
  %exc = ptrtoint ptr %idp to i64
  ret i64 %exc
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

define linkonce_odr ptr @__ada_message_export() nounwind {
entry:
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %copy, label %shared
shared:
  ret ptr %detail
copy:
  %length = call i64 @strlen(ptr %detail)
  %room = add i64 %length, 1
  %block = call ptr @malloc(i64 %room)
  %lost = icmp eq ptr %block, null
  br i1 %lost, label %none, label %fill
none:
  ret ptr null
fill:
  call void @llvm.memcpy.p0.p0.i64(ptr %block, ptr %detail, i64 %room, i1 false)
  %address = ptrtoint ptr %block to i64
  %marked = or i64 %address, 1
  %handle = inttoptr i64 %marked to ptr
  ret ptr %handle
}

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; ---- One mutual-exclusion word, 0 free and -1 held, over a parked
;      count beside it: a task's entry queue and a protected object
;      each keep one in their own storage, and each takes it through
;      here.  A thread that holds one never asks for the runtime
;      lock: the order is always runtime lock first, own lock second
define linkonce_odr void @__ada_lock_word(ptr %lw, ptr %lp) {
entry:
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %got = cmpxchg ptr %lw, i32 0, i32 -1 acquire monotonic
  %ok = extractvalue { i32, i1 } %got, 1
  br i1 %ok, label %out, label %busy
busy:
  %fresh = icmp slt i32 %b, 0
  br i1 %fresh, label %ask, label %have
ask:
  %asked = call i32 @__ada_spin_budget()
  br label %have
have:
  %budget = phi i32 [ %asked, %ask ], [ %b, %busy ]
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, %budget
  br i1 %keep, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %try
park:
  %held = extractvalue { i32, i1 } %got, 0
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 %held, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_unlock_word(ptr %lw, ptr %lp) {
  store atomic i32 0, ptr %lw release, align 4
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_lock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_unlock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; ---- What a spin is worth right now: one unit of budget per online
;      core, never more than the cap, nothing at all on a uniprocessor
;      where the holder cannot be running beside us, and only a token
;      when the task threads already outnumber the cores
define linkonce_odr i32 @__ada_spin_budget() nounwind willreturn {
entry:
  %cores = load atomic i32, ptr @__ada_spin_cores monotonic, align 4
  %unknown = icmp slt i32 %cores, 1
  br i1 %unknown, label %flat, label %known
flat:
  ret i32 16384
known:
  %alone = icmp eq i32 %cores, 1
  br i1 %alone, label %cold, label %share
share:
  %threads = load atomic i32, ptr @__ada_task_threads monotonic, align 4
  %runnable = add i32 %threads, 1
  %crowded = icmp sgt i32 %runnable, %cores
  br i1 %crowded, label %token, label %room
token:
  ret i32 64
room:
  %wide = icmp sgt i32 %cores, 8
  %spread = select i1 %wide, i32 8, i32 %cores
  %budget = mul i32 %spread, 2048
  ret i32 %budget
cold:
  ret i32 0
}

define linkonce_odr void @__ada_master_disown(ptr %rec) {
entry:
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %walk
walk:
  %oh = getelementptr i8, ptr %owner, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  br label %loop
loop:
  %slot = phi ptr [ %oh, %walk ], [ %np, %step ]
  %node = load ptr, ptr %slot
  %end = icmp eq ptr %node, null
  br i1 %end, label %done, label %chk
chk:
  %hit = icmp eq ptr %node, %rec
  br i1 %hit, label %unlink, label %step
unlink:
  %np2 = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  %next = load ptr, ptr %np2
  store ptr %next, ptr %slot
  br label %done
step:
  %np = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  br label %loop
done:
  ret void
}

define linkonce_odr void @__ada_all_tasks_unlink(ptr %tcb) {
entry:
  %nxp = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %restart
restart:
  %head = load atomic ptr, ptr @__all_tasks acquire, align 8
  %ishead = icmp eq ptr %head, %tcb
  br i1 %ishead, label %pophead, label %walkstart
pophead:
  %nx = load ptr, ptr %nxp
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %nx acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %out, label %restart  ; a push made this interior
walkstart:
  %none = icmp eq ptr %head, null
  br i1 %none, label %out, label %walk
walk:
  %prev = phi ptr [ %head, %walkstart ], [ %cur, %step ]
  %pnp = getelementptr i8, ptr %prev, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %cur = load ptr, ptr %pnp
  %atend = icmp eq ptr %cur, null
  br i1 %atend, label %out, label %chk
chk:
  %hit = icmp eq ptr %cur, %tcb
  br i1 %hit, label %unlink, label %step
step:
  br label %walk
unlink:
  %nx2 = load ptr, ptr %nxp
  store ptr %nx2, ptr %pnp
  br label %out
out:
  ret void
}

define linkonce_odr void @__ada_master_release(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  call void @__ada_master_disown(ptr %rec)
  %headp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  %rp = getelementptr i8, ptr %rec, i64 49  ; Master_Record.RECLAIM_DEPENDENTS
  %rd = load i8, ptr %rp
  %reclaim = icmp ne i8 %rd, 0
  br i1 %reclaim, label %uloop, label %keep
keep:
  call void @__ada_rt_unlock()
  br label %pop
uloop:
  %ut = phi ptr [ %head, %entry ], [ %unext, %ubody ]
  %uend = icmp eq ptr %ut, null
  br i1 %uend, label %unlocked, label %ubody
ubody:
  call void @__ada_all_tasks_unlink(ptr %ut)
  %unp = getelementptr i8, ptr %ut, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %unext = load ptr, ptr %unp
  br label %uloop
unlocked:
  call void @__ada_rt_unlock()
  br label %floop
floop:
  %ft = phi ptr [ %head, %unlocked ], [ %fnext, %fbody ]
  %fend = icmp eq ptr %ft, null
  br i1 %fend, label %pop, label %fbody
fbody:
  %fnp = getelementptr i8, ptr %ft, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %fnext = load ptr, ptr %fnp
  %fdp = getelementptr i8, ptr %ft, i64 144  ; Task_Control_Block.DISCRIMINANT_BLOCK
  %fdb = load ptr, ptr %fdp
  call void @free(ptr %fdb)
  %fal = getelementptr i8, ptr %ft, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %ffh = load ptr, ptr @__tcb_free
  store ptr %ffh, ptr %fal  ; RM 9.4: dies with its master, block reused
  store ptr %ft, ptr @__tcb_free
  br label %floop
pop:
  %pp = getelementptr i8, ptr %rec, i64 8  ; Master_Record.ENCLOSING_MASTER
  %prev = load ptr, ptr %pp
  store ptr %prev, ptr @__master_chain
  %flh = load ptr, ptr @__master_free
  store ptr %flh, ptr %pp  ; freelist threads the enclosing link
  store ptr %rec, ptr @__master_free
  ret void
}

; the dependents of a master re-test their terminate condition when
; the master's state moves: at its completion, and when its awake
; count reaches zero
define linkonce_odr void @__ada_master_signal_dependents(ptr %rec) {
entry:
  %hp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load atomic ptr, ptr %hp acquire, align 8
  br label %loop
loop:
  %dep = phi ptr [ %head, %entry ], [ %next, %body ]
  %end = icmp eq ptr %dep, null
  br i1 %end, label %out, label %body
body:
  call void @__ada_task_signal(ptr %dep)
  %np = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %next = load ptr, ptr %np
  br label %loop
out:
  ret void
}

define linkonce_odr void @__ada_master_complete(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  %fp = getelementptr i8, ptr %rec, i64 48  ; Master_Record.DONE
  store i8 1, ptr %fp
  call void @__ada_master_signal_dependents(ptr %rec)
  call void @__ada_rt_unlock()
  ret void
}

define linkonce_odr ptr @__ada_master_current() {
entry:
  %rec = load ptr, ptr @__master_chain
  ret ptr %rec
}

define linkonce_odr void @__ada_master_unwind(ptr %saved) {
entry:
  br label %check
check:
  %cur = call ptr @__ada_master_current()
  %atsaved = icmp eq ptr %cur, %saved
  br i1 %atsaved, label %done, label %chknull
chknull:
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %done, label %flag
flag:
  call void @__ada_master_complete(ptr %cur)  ; master complete (unwind)
  br label %complete_pass
complete_pass:
  call void @__ada_rt_lock()
  %headp = getelementptr i8, ptr %cur, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  br label %cloop
cloop:
  %ctcb = phi ptr [ %head, %complete_pass ], [ %cnext, %cstep ]
  %cdone = icmp eq ptr %ctcb, null
  br i1 %cdone, label %join_pass, label %cbody
cbody:
  %ctid_slot = getelementptr i8, ptr %ctcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %ctid = load ptr, ptr %ctid_slot
  %unactivated = icmp eq ptr %ctid, null
  br i1 %unactivated, label %cmark, label %cstep
cmark:
  call void @__ada_task_complete(ptr %ctcb, i8 1)  ; completed without activation, hence terminated
  br label %cstep
cstep:
  %cnp = getelementptr i8, ptr %ctcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %cnext = load ptr, ptr %cnp
  br label %cloop
join_pass:
  call void @__ada_rt_unlock()
  br label %jloop
jloop:
  %jtcb = phi ptr [ %head, %join_pass ], [ %jnext, %jbody ]
  %jdone = icmp eq ptr %jtcb, null
  br i1 %jdone, label %pop, label %jbody
jbody:
  call void @__ada_task_join(ptr %jtcb)
  %jnp = getelementptr i8, ptr %jtcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %jnext = load ptr, ptr %jnp
  br label %jloop
pop:
  call void @__ada_master_release(ptr %cur)
  br label %check
done:
  ret void
}

define linkonce_odr void @__ada_task_join(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %peek = load ptr, ptr %tid_slot
  %pn = icmp eq ptr %peek, null
  br i1 %pn, label %done, label %claim
claim:
  call void @__ada_rt_lock()
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %tn = icmp eq ptr %tid, null
  br i1 %tn, label %done, label %join
join:
  %_thdn = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %done
done:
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

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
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



; External Ada subprogram declarations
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

; Protected type: Mailbox
  ; [sparrow-http-delivery.ads:65:4]
  ; VAR Mailboxes : {ptr, ptr}
@sparrow__http__delivery__mailboxes = global {ptr, ptr} zeroinitializer, align 8
  ; [sparrow-http-delivery.ads:66:4]
  ; VAR Wakers : {ptr, ptr}
@sparrow__http__delivery__wakers = global {ptr, ptr} zeroinitializer, align 8
  ; [sparrow-http-delivery.ads:81:4]
  ; VAR Live : {ptr, ptr}
@sparrow__http__delivery__live = global {ptr, ptr} zeroinitializer, align 8
  ; [sparrow-http-delivery.ads:105:4]
  ; CONST Max_Endpoints : i32
  ; [sparrow-http-delivery.ads:108:4]
  ; VAR Endpoints : ptr
@sparrow__http__delivery__endpoints = global [64 x [45 x i8]] zeroinitializer, align 4
  ; [sparrow-http-delivery.ads:109:4]
  ; VAR Endpoint_Total : i32
@sparrow__http__delivery__endpoint_total = global i32 0
  ; [sparrow-http-delivery.ads:118:4]
  ; CONST Pipe_Capacity : i32
  ; [sparrow-http-delivery.ads:119:4]
  ; CONST Client_Closed : i16
@sparrow__http__delivery__client_closed = linkonce_odr constant i16 499
; Protected type: Body_Pipe
  ; [sparrow-http-delivery.ads:159:4]
  ; CONST Max_Lanes : i32
  ; [sparrow-http-delivery.ads:179:4]
  ; VAR Lanes : {ptr, ptr}
@sparrow__http__delivery__lanes = global {ptr, ptr} zeroinitializer, align 8
  ; [sparrow-http-delivery.ads:189:4]
  ; VAR Pipes : {ptr, ptr}
@sparrow__http__delivery__pipes = global {ptr, ptr} zeroinitializer, align 8

; ============================================================
; PROCEDURE Free
  ; [sparrow-http-delivery.adb:8:4]
; ============================================================
define void @sparrow__http__delivery__free_s3915727076(ptr nonnull noalias dereferenceable(8) %p0) {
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
  %item_s12574 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:9:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr %item_s12574
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-delivery.adb:10:10]
  ; CALL Free
  ; apply Free (procedure)
  %t10 = load ptr, ptr %item_s12574
  %t11 = icmp eq ptr %t10, null
  br i1 %t11, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; access check (null dereference)
  unreachable
L7:
  %t13 = getelementptr i8, ptr %t10, i64 1  ; field
  call void @sparrow__http__requests__free_s3796603901(ptr %t13)
  ; [sparrow-http-delivery.adb:11:10]
  ; CALL Free
  ; apply Free (procedure)
  %t14 = load ptr, ptr %item_s12574
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L9, label %L10, !prof !0
L9:
  br label %L8  ; access check (null dereference)
L10:
  %t16 = getelementptr i8, ptr %t14, i64 1652  ; field
  call void @sparrow__http__responses__free_s4078500789(ptr %t16)
  ; [sparrow-http-delivery.adb:12:10]
  ; CALL Free
  ; apply Free (procedure)
  %t17 = load ptr, ptr %item_s12574
  %t18 = icmp eq ptr %t17, null
  br i1 %t18, label %L11, label %L12, !prof !0
L11:
  br label %L8  ; access check (null dereference)
L12:
  %t19 = getelementptr i8, ptr %t17, i64 1711  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t19)
  ; [sparrow-http-delivery.adb:13:10]
  ; CALL Deallocate
  ; apply Deallocate (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t21 = load ptr, ptr %item_s12574
  %t22 = icmp eq ptr %t21, null
  br i1 %t22, label %L13, label %L14
L14:
  %t23 = add i64 0, 1894  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__http__delivery__job_access, ptr %t21, i64 %t23)
  br label %L13
L13:
  store ptr null, ptr %item_s12574
  br label %L3
L5:
  br label %L3
  ; -- END IF
L3:
  ret void
}


; ============================================================
; FUNCTION Id_Of
  ; [sparrow-http-delivery.adb:17:4]
; ============================================================
define i128 @sparrow__http__delivery__id_of_s3130228604(ptr nonnull readonly nocapture dereferenceable(1894) %p0) inlinehint nounwind uwtable {
entry:
  %t5 = alloca [16 x i8]  ; record aggregate
  %item_s12575 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:18:7]
  ; RETURN from Id_Of
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = getelementptr i8, ptr %item_s12575, i64 1737  ; field
  %t9 = load i32, ptr %t8  ; .Reactor
  store i32 %t9, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 4  ; field
  %t12 = getelementptr i8, ptr %item_s12575, i64 1741  ; field
  %t13 = load i32, ptr %t12  ; .Slot
  store i32 %t13, ptr %t10
  %t14 = getelementptr i8, ptr %t5, i64 8  ; field
  %t16 = getelementptr i8, ptr %item_s12575, i64 1745  ; field
  %t17 = load i32, ptr %t16  ; .Generation
  store i32 %t17, ptr %t14
  %t18 = getelementptr i8, ptr %t5, i64 12  ; field
  %t20 = getelementptr i8, ptr %item_s12575, i64 1749  ; field
  %t21 = load i32, ptr %t20  ; .Stream
  store i32 %t21, ptr %t18
  %t22 = load i128, ptr %t5, align 1  ; the result travels in registers
  ret i128 %t22
}


; Protected body: Mailbox

; ============================================================
; PROCEDURE Push
  ; [sparrow-http-delivery.adb:22:7]
; ============================================================
define void @sparrow__http__delivery__mailbox__push_s3915727076(ptr %__po, ptr nonnull noalias nocapture dereferenceable(8) %p0) {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__mailbox__first_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__mailbox__last_s0 = getelementptr i8, ptr %__po, i64 56  ; protected component
  %item_s12576 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:23:10]
  ; ASSIGN .Next :=
  %t6 = load ptr, ptr %item_s12576
  %t7 = icmp eq ptr %t6, null
  br i1 %t7, label %L19, label %L20, !prof !0
L19:
  br label %L21
L21:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L20:
  %t9 = getelementptr i8, ptr %t6, i64 1886  ; field
  %t10 = inttoptr i64 0 to ptr
  store ptr %t10, ptr %t9  ; assignment
  ; [sparrow-http-delivery.adb:24:10]
  ; IF statement
  ; -- evaluate condition
  %t11 = load ptr, ptr %sparrow__http__delivery__mailbox__last_s0
  %t12 = inttoptr i64 0 to ptr
  %t13 = icmp eq ptr %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L23, label %L24  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L23:
  ; [sparrow-http-delivery.adb:25:13]
  ; ASSIGN First :=
  %t16 = load ptr, ptr %item_s12576
  store ptr %t16, ptr %sparrow__http__delivery__mailbox__first_s0  ; assignment
  br label %L22
L24:
  ; -- ELSE branch
  ; [sparrow-http-delivery.adb:27:13]
  ; ASSIGN .Next :=
  %t18 = load ptr, ptr %sparrow__http__delivery__mailbox__last_s0
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L25, label %L26, !prof !0
L25:
  br label %L21  ; access check (null dereference)
L26:
  %t20 = getelementptr i8, ptr %t18, i64 1886  ; field
  %t21 = load ptr, ptr %item_s12576
  store ptr %t21, ptr %t20  ; assignment
  br label %L22
  ; -- END IF
L22:
  ; [sparrow-http-delivery.adb:29:10]
  ; ASSIGN Last :=
  %t22 = load ptr, ptr %item_s12576
  store ptr %t22, ptr %sparrow__http__delivery__mailbox__last_s0  ; assignment
  ; [sparrow-http-delivery.adb:30:10]
  ; ASSIGN Item :=
  %t24 = inttoptr i64 0 to ptr
  store ptr %t24, ptr %item_s12576  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Take_All
  ; [sparrow-http-delivery.adb:33:7]
; ============================================================
define void @sparrow__http__delivery__mailbox__take_all_s3915727076(ptr %__po, ptr nonnull noalias nocapture dereferenceable(8) %p0) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__mailbox__first_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__mailbox__last_s0 = getelementptr i8, ptr %__po, i64 56  ; protected component
  %chain_s12577 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:34:10]
  ; ASSIGN Chain :=
  %t6 = load ptr, ptr %sparrow__http__delivery__mailbox__first_s0
  store ptr %t6, ptr %chain_s12577  ; assignment
  ; [sparrow-http-delivery.adb:35:10]
  ; ASSIGN First :=
  %t8 = inttoptr i64 0 to ptr
  store ptr %t8, ptr %sparrow__http__delivery__mailbox__first_s0  ; assignment
  ; [sparrow-http-delivery.adb:36:10]
  ; ASSIGN Last :=
  %t10 = inttoptr i64 0 to ptr
  store ptr %t10, ptr %sparrow__http__delivery__mailbox__last_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Post
  ; [sparrow-http-delivery.adb:41:4]
; ============================================================
define void @sparrow__http__delivery__post_s3915727076(ptr nonnull noalias dereferenceable(8) %p0) personality ptr @__ada_personality {
entry:
  %boxes_s12579 = alloca {ptr, ptr}
  %alarms_s12580 = alloca {ptr, ptr}
  %t45 = alloca ptr  ; copy-in/copy-out temp
  %reactor_s12581 = alloca i32
  %t53 = alloca ptr  ; copy-in/copy-out temp
  %t82 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L30, label %L29, !prof !1  ; stack extent probe
L29:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L30
L30:
  %item_s12578 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:42:7]
  ; CONST Boxes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__http__delivery__mailboxes
  store {ptr, ptr} %t5, ptr %boxes_s12579
  ; [sparrow-http-delivery.adb:43:7]
  ; CONST Alarms : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr @sparrow__http__delivery__wakers
  store {ptr, ptr} %t6, ptr %alarms_s12580
  ; [sparrow-http-delivery.adb:45:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %boxes_s12579
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check34
Lorelse_check34:
  br i1 %t12, label %Lorelse_done33, label %Lorelse_right32
Lorelse_right32:
  %t13 = load {ptr, ptr}, ptr %alarms_s12580
  %t14 = inttoptr i64 0 to ptr
  %t16 = extractvalue {ptr, ptr} %t13, 0
  %t15 = icmp eq ptr %t16, %t14
  %t17 = zext i1 %t15 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge35
Lorelse_merge35:
  br label %Lorelse_done33
Lorelse_done33:
  %t19 = phi i1 [ true, %Lorelse_check34 ], [ %t18, %Lorelse_merge35 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check38
Lorelse_check38:
  br i1 %t21, label %Lorelse_done37, label %Lorelse_right36
Lorelse_right36:
  %t22 = load ptr, ptr %item_s12578
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L39, label %L40, !prof !0
L39:
  br label %L41
L41:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L40:
  %t25 = getelementptr i8, ptr %t22, i64 1737  ; field
  %t26 = load i32, ptr %t25  ; .Reactor
  %t27 = load {ptr, ptr}, ptr %boxes_s12579
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %t29 = icmp eq ptr %a.data, null
  br i1 %t29, label %L42, label %L43, !prof !0
L42:
  br label %L41  ; access-to-object attribute prefix is null
L43:
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = icmp sge i32 %t26, %a1.first
  %t36 = icmp sle i32 %t26, %a1.last
  %t37 = and i1 %t35, %t36
  %t38 = xor i1 %t37, 1
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_merge44
Lorelse_merge44:
  br label %Lorelse_done37
Lorelse_done37:
  %t41 = phi i1 [ true, %Lorelse_check38 ], [ %t40, %Lorelse_merge44 ]
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L45, label %L46  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L45:
  ; [sparrow-http-delivery.adb:46:10]
  ; CALL Free
  ; apply Free (procedure)
  %t46 = load ptr, ptr %item_s12578
  store ptr %t46, ptr %t45  ; copy-in
  call void @sparrow__http__delivery__free_s3915727076(ptr %t45)
  %t47 = load ptr, ptr %t45  ; copy-out
  store ptr %t47, ptr %item_s12578  ; OUT param copy-back
  ; [sparrow-http-delivery.adb:47:10]
  ; RETURN from Post
  ret void
L46:
  br label %L31
  ; -- END IF
L31:
  ; [sparrow-http-delivery.adb:49:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-delivery.adb:50:10]
  ; CONST Reactor : i32
  %t48 = load ptr, ptr %item_s12578
  %t49 = icmp eq ptr %t48, null
  br i1 %t49, label %L47, label %L48, !prof !0
L47:
  br label %L41  ; access check (null dereference)
L48:
  %t50 = getelementptr i8, ptr %t48, i64 1737  ; field
  %t51 = load i32, ptr %t50  ; .Reactor
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t51, ptr %reactor_s12581
  ; [sparrow-http-delivery.adb:52:10]
  ; CALL Push
  ; apply Push (procedure)
  %t54 = load ptr, ptr %item_s12578
  store ptr %t54, ptr %t53  ; copy-in
  %t55 = load i1, ptr @sparrow__http__delivery__mailbox__push_s3915727076.elab  ; access-before-elaboration flag of Push
  br i1 %t55, label %L50, label %L49, !prof !1
L49:
  br label %L51
L51:
  %t56 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t56)  ; subprogram body not yet elaborated
  unreachable
L50:
  %t57 = load {ptr, ptr}, ptr %boxes_s12579
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = icmp eq ptr %a.data.58, null
  br i1 %t64, label %L52, label %L53, !prof !0
L52:
  br label %L41  ; access check (null dereference)
L53:
  %t65 = load i32, ptr %reactor_s12581, !range !7
  %a.last = sext i32 %t65 to i64
  %t67 = sext i32 %a1.first.61 to i64
  %t68 = sext i32 %a1.last.63 to i64
  %index.offset = sub i64 %a.last, %t67  ; index - first
  %t70 = sub i64 %t68, %t67
  %t71 = add i64 %t70, 1
  %t72 = icmp slt i64 %t71, 1
  %index.room = select i1 %t72, i64 0, i64 %t71  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L54, label %L55, !prof !0
L54:
  br label %L41  ; index check failed
L55:
  %t75 = sext i32 %t65 to i64
  %t76 = sext i32 %a1.first.61 to i64
  %elt.offset = sub nsw i64 %t75, %t76  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [64 x i8], ptr %a.data.58, i64 %elt.offset  ; &A (I) (composite component)
  %t79 = add i32 0, 0  ; static level
  %t80 = getelementptr i8, ptr %a.elt.addr, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t79, ptr %t80 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %a.elt.addr)
  %t81 = call ptr @__ada_master_current()
  store ptr %t81, ptr %t82
  br label %L57
L59:
  %t83 = load ptr, ptr %t82
  call void @__ada_master_unwind(ptr %t83)
  br label %L58
L57:
  invoke void @sparrow__http__delivery__mailbox__push_s3915727076(ptr %a.elt.addr, ptr %t53)
          to label %L61 unwind label %L60
L61:
  %t84 = load ptr, ptr %t53  ; copy-out
  store ptr %t84, ptr %item_s12578  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr %a.elt.addr)
  br label %L56
L60:
  %t85 = landingpad { ptr, i32 }
          cleanup
  br label %L59
L58:
  call void @__ada_prot_unlock(ptr %a.elt.addr)
  call void @__ada_reraise()
  unreachable
L56:
  ; [sparrow-http-delivery.adb:53:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  ; apply Alarms (symbol)
  %t86 = load {ptr, ptr}, ptr %alarms_s12580
  %a.data.87 = extractvalue {ptr, ptr} %t86, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = icmp eq ptr %a.data.87, null
  br i1 %t93, label %L63, label %L64, !prof !0
L63:
  br label %L41  ; access check (null dereference)
L64:
  %t94 = load i32, ptr %reactor_s12581, !range !7
  %a.last.95 = sext i32 %t94 to i64
  %t96 = sext i32 %a1.first.90 to i64
  %t97 = sext i32 %a1.last.92 to i64
  %index.offset.98 = sub i64 %a.last.95, %t96  ; index - first
  %t99 = sub i64 %t97, %t96
  %t100 = add i64 %t99, 1
  %t101 = icmp slt i64 %t100, 1
  %index.room.102 = select i1 %t101, i64 0, i64 %t100  ; the elements
  %index.outside.103 = icmp uge i64 %index.offset.98, %index.room.102
  br i1 %index.outside.103, label %L65, label %L66, !prof !0
L65:
  br label %L41  ; index check failed
L66:
  %t104 = sext i32 %t94 to i64
  %t105 = sext i32 %a1.first.90 to i64
  %elt.offset.106 = sub nsw i64 %t104, %t105  ; index - A'FIRST
  %a.elt.addr.107 = getelementptr inbounds [16 x i8], ptr %a.data.87, i64 %elt.offset.106  ; &A (I) (composite component)
  %t108 = call i8 @sparrow__io__events__is_open_s2185952772(ptr %a.elt.addr.107)
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L67, label %L68  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L67:
  ; [sparrow-http-delivery.adb:54:13]
  ; CALL Signal
  ; apply Signal (procedure)
  ; apply Alarms (symbol)
  %t110 = load {ptr, ptr}, ptr %alarms_s12580
  %a.data.111 = extractvalue {ptr, ptr} %t110, 0
  %a.bounds.112 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %t117 = icmp eq ptr %a.data.111, null
  br i1 %t117, label %L69, label %L70, !prof !0
L69:
  br label %L41  ; access check (null dereference)
L70:
  %t118 = load i32, ptr %reactor_s12581, !range !7
  %a.last.119 = sext i32 %t118 to i64
  %t120 = sext i32 %a1.first.114 to i64
  %t121 = sext i32 %a1.last.116 to i64
  %index.offset.122 = sub i64 %a.last.119, %t120  ; index - first
  %t123 = sub i64 %t121, %t120
  %t124 = add i64 %t123, 1
  %t125 = icmp slt i64 %t124, 1
  %index.room.126 = select i1 %t125, i64 0, i64 %t124  ; the elements
  %index.outside.127 = icmp uge i64 %index.offset.122, %index.room.126
  br i1 %index.outside.127, label %L71, label %L72, !prof !0
L71:
  br label %L41  ; index check failed
L72:
  %t128 = sext i32 %t118 to i64
  %t129 = sext i32 %a1.first.114 to i64
  %elt.offset.130 = sub nsw i64 %t128, %t129  ; index - A'FIRST
  %a.elt.addr.131 = getelementptr inbounds [16 x i8], ptr %a.data.111, i64 %elt.offset.130  ; &A (I) (composite component)
  call void @sparrow__io__events__signal_s3294666273(ptr %a.elt.addr.131)
  br label %L62
L68:
  br label %L62
  ; -- END IF
L62:
  ret void
}


; ============================================================
; FUNCTION Is_Live
  ; [sparrow-http-delivery.adb:59:4]
; ============================================================
define i8 @sparrow__http__delivery__is_live_s3565073231(ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %table_s12583 = alloca {ptr, ptr}
  %id_s12582 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:60:7]
  ; CONST Table : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__http__delivery__live
  store {ptr, ptr} %t5, ptr %table_s12583
  ; [sparrow-http-delivery.adb:62:7]
  ; RETURN from Is_Live
  %t6 = load {ptr, ptr}, ptr %table_s12583
  %t7 = inttoptr i64 0 to ptr
  %t9 = extractvalue {ptr, ptr} %t6, 0
  %t8 = icmp ne ptr %t9, %t7
  %t10 = zext i1 %t8 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check77
Landthen_check77:
  br i1 %t11, label %Landthen_right75, label %Landthen_done76
Landthen_right75:
  %t13 = getelementptr i8, ptr %id_s12582, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .Reactor
  %t15 = load {ptr, ptr}, ptr %table_s12583
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %t17 = icmp eq ptr %a.data, null
  br i1 %t17, label %L78, label %L79, !prof !0
L78:
  br label %L80
L80:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access-to-object attribute prefix is null
  unreachable
L79:
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = icmp sge i32 %t14, %a1.first
  %t25 = icmp sle i32 %t14, %a1.last
  %t26 = and i1 %t24, %t25
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Landthen_merge81
Landthen_merge81:
  br label %Landthen_done76
Landthen_done76:
  %t29 = phi i1 [ false, %Landthen_check77 ], [ %t28, %Landthen_merge81 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Landthen_check84
Landthen_check84:
  br i1 %t31, label %Landthen_right82, label %Landthen_done83
Landthen_right82:
  ; apply Table (symbol)
  %t32 = load {ptr, ptr}, ptr %table_s12583
  %a.data.33 = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = icmp eq ptr %a.data.33, null
  br i1 %t39, label %L85, label %L86, !prof !0
L85:
  br label %L80  ; access check (null dereference)
L86:
  %t41 = getelementptr i8, ptr %id_s12582, i64 0  ; field
  %t42 = load i32, ptr %t41  ; .Reactor
  %a.last = sext i32 %t42 to i64
  %t44 = sext i32 %a1.first.36 to i64
  %t45 = sext i32 %a1.last.38 to i64
  %index.offset = sub i64 %a.last, %t44  ; index - first
  %t47 = sub i64 %t45, %t44
  %t48 = add i64 %t47, 1
  %t49 = icmp slt i64 %t48, 1
  %index.room = select i1 %t49, i64 0, i64 %t48  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L87, label %L88, !prof !0
L87:
  br label %L80  ; index check failed
L88:
  %t52 = sext i32 %t42 to i64
  %t53 = sext i32 %a1.first.36 to i64
  %elt.offset = sub nsw i64 %t52, %t53  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds {ptr, ptr}, ptr %a.data.33, i64 %elt.offset  ; &A (I)
  %a.elt = load {ptr, ptr}, ptr %a.elt.addr  ; A (I)
  %t57 = inttoptr i64 0 to ptr
  %t59 = extractvalue {ptr, ptr} %a.elt, 0
  %t58 = icmp ne ptr %t59, %t57
  %t60 = zext i1 %t58 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Landthen_merge89
Landthen_merge89:
  br label %Landthen_done83
Landthen_done83:
  %t62 = phi i1 [ false, %Landthen_check84 ], [ %t61, %Landthen_merge89 ]
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Landthen_check92
Landthen_check92:
  br i1 %t64, label %Landthen_right90, label %Landthen_done91
Landthen_right90:
  %t66 = getelementptr i8, ptr %id_s12582, i64 4  ; field
  %t67 = load i32, ptr %t66  ; .Slot
  ; apply Table (symbol)
  %t68 = load {ptr, ptr}, ptr %table_s12583
  %a.data.69 = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t75 = icmp eq ptr %a.data.69, null
  br i1 %t75, label %L93, label %L94, !prof !0
L93:
  br label %L80  ; access check (null dereference)
L94:
  %t77 = getelementptr i8, ptr %id_s12582, i64 0  ; field
  %t78 = load i32, ptr %t77  ; .Reactor
  %a.last.79 = sext i32 %t78 to i64
  %t80 = sext i32 %a1.first.72 to i64
  %t81 = sext i32 %a1.last.74 to i64
  %index.offset.82 = sub i64 %a.last.79, %t80  ; index - first
  %t83 = sub i64 %t81, %t80
  %t84 = add i64 %t83, 1
  %t85 = icmp slt i64 %t84, 1
  %index.room.86 = select i1 %t85, i64 0, i64 %t84  ; the elements
  %index.outside.87 = icmp uge i64 %index.offset.82, %index.room.86
  br i1 %index.outside.87, label %L95, label %L96, !prof !0
L95:
  br label %L80  ; index check failed
L96:
  %t88 = sext i32 %t78 to i64
  %t89 = sext i32 %a1.first.72 to i64
  %elt.offset.90 = sub nsw i64 %t88, %t89  ; index - A'FIRST
  %a.elt.addr.91 = getelementptr inbounds {ptr, ptr}, ptr %a.data.69, i64 %elt.offset.90  ; &A (I)
  %a.elt.92 = load {ptr, ptr}, ptr %a.elt.addr.91  ; A (I)
  %a.data.93 = extractvalue {ptr, ptr} %a.elt.92, 0
  %t94 = icmp eq ptr %a.data.93, null
  br i1 %t94, label %L97, label %L98, !prof !0
L97:
  br label %L80  ; access-to-object attribute prefix is null
L98:
  %a.bounds.95 = extractvalue {ptr, ptr} %a.elt.92, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp sge i32 %t67, %a1.first.97
  %t101 = icmp sle i32 %t67, %a1.last.99
  %t102 = and i1 %t100, %t101
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Landthen_merge99
Landthen_merge99:
  br label %Landthen_done91
Landthen_done91:
  %t105 = phi i1 [ false, %Landthen_check92 ], [ %t104, %Landthen_merge99 ]
  %t106 = zext i1 %t105 to i8
  %t107 = icmp ne i8 %t106, 0
  br label %Landthen_check102
Landthen_check102:
  br i1 %t107, label %Landthen_right100, label %Landthen_done101
Landthen_right100:
  ; apply NATURAL (type conversion)
  ; apply Table (symbol)
  %t108 = load {ptr, ptr}, ptr %table_s12583
  %a.data.109 = extractvalue {ptr, ptr} %t108, 0
  %a.bounds.110 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  %a1.first.112 = load i32, ptr %a1.first.addr.111
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.114 = load i32, ptr %a1.last.addr.113
  %t115 = icmp eq ptr %a.data.109, null
  br i1 %t115, label %L103, label %L104, !prof !0
L103:
  br label %L80  ; access check (null dereference)
L104:
  %t117 = getelementptr i8, ptr %id_s12582, i64 0  ; field
  %t118 = load i32, ptr %t117  ; .Reactor
  %a.last.119 = sext i32 %t118 to i64
  %t120 = sext i32 %a1.first.112 to i64
  %t121 = sext i32 %a1.last.114 to i64
  %index.offset.122 = sub i64 %a.last.119, %t120  ; index - first
  %t123 = sub i64 %t121, %t120
  %t124 = add i64 %t123, 1
  %t125 = icmp slt i64 %t124, 1
  %index.room.126 = select i1 %t125, i64 0, i64 %t124  ; the elements
  %index.outside.127 = icmp uge i64 %index.offset.122, %index.room.126
  br i1 %index.outside.127, label %L105, label %L106, !prof !0
L105:
  br label %L80  ; index check failed
L106:
  %t128 = sext i32 %t118 to i64
  %t129 = sext i32 %a1.first.112 to i64
  %elt.offset.130 = sub nsw i64 %t128, %t129  ; index - A'FIRST
  %a.elt.addr.131 = getelementptr inbounds {ptr, ptr}, ptr %a.data.109, i64 %elt.offset.130  ; &A (I)
  %a.elt.132 = load {ptr, ptr}, ptr %a.elt.addr.131  ; A (I)
  %a.data.133 = extractvalue {ptr, ptr} %a.elt.132, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %a.elt.132, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = icmp eq ptr %a.data.133, null
  br i1 %t139, label %L107, label %L108, !prof !0
L107:
  br label %L80  ; access check (null dereference)
L108:
  %t141 = getelementptr i8, ptr %id_s12582, i64 4  ; field
  %t142 = load i32, ptr %t141  ; .Slot
  %a.last.143 = sext i32 %t142 to i64
  %t144 = sext i32 %a1.first.136 to i64
  %t145 = sext i32 %a1.last.138 to i64
  %index.offset.146 = sub i64 %a.last.143, %t144  ; index - first
  %t147 = sub i64 %t145, %t144
  %t148 = add i64 %t147, 1
  %t149 = icmp slt i64 %t148, 1
  %index.room.150 = select i1 %t149, i64 0, i64 %t148  ; the elements
  %index.outside.151 = icmp uge i64 %index.offset.146, %index.room.150
  br i1 %index.outside.151, label %L109, label %L110, !prof !0
L109:
  br label %L80  ; index check failed
L110:
  %t152 = sext i32 %t142 to i64
  %t153 = sext i32 %a1.first.136 to i64
  %elt.offset.154 = sub nsw i64 %t152, %t153  ; index - A'FIRST
  %a.elt.addr.155 = getelementptr inbounds i32, ptr %a.data.133, i64 %elt.offset.154  ; &A (I)
  %a.elt.156 = load atomic volatile i32, ptr %a.elt.addr.155 seq_cst, align 4  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  %t158 = getelementptr i8, ptr %id_s12582, i64 8  ; field
  %t159 = load i32, ptr %t158  ; .Generation
  %t160 = add i32 0, 1
  %t162 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t159, i32 %t160)
  %t163 = extractvalue {i32, i1} %t162, 0
  %t164 = extractvalue {i32, i1} %t162, 1
  br i1 %t164, label %L111, label %L112, !prof !0
L111:
  br label %L80  ; arithmetic overflow
L112:
  %t165 = icmp eq i32 %a.elt.156, %t163
  %t166 = zext i1 %t165 to i8
  %t167 = icmp ne i8 %t166, 0
  br label %Landthen_merge113
Landthen_merge113:
  br label %Landthen_done101
Landthen_done101:
  %t168 = phi i1 [ false, %Landthen_check102 ], [ %t167, %Landthen_merge113 ]
  %t169 = zext i1 %t168 to i8
  %t170 = icmp ne i8 %t169, 0
  br label %Landthen_check116
Landthen_check116:
  br i1 %t170, label %Landthen_right114, label %Landthen_done115
Landthen_right114:
  %t172 = getelementptr i8, ptr %id_s12582, i64 12  ; field
  %t173 = load i32, ptr %t172  ; .Stream
  %t174 = add i32 0, 0
  %t175 = icmp eq i32 %t173, %t174
  %t176 = zext i1 %t175 to i8
  %t177 = icmp ne i8 %t176, 0
  br label %Lorelse_check119
Lorelse_check119:
  br i1 %t177, label %Lorelse_done118, label %Lorelse_right117
Lorelse_right117:
  ; apply Lane_Of (function)
  %t179 = call i32 @sparrow__http__delivery__lane_of_s3523142677(ptr %id_s12582)
  %t180 = add i32 0, 0
  %t181 = icmp ne i32 %t179, %t180
  %t182 = zext i1 %t181 to i8
  %t183 = icmp ne i8 %t182, 0
  br label %Lorelse_merge120
Lorelse_merge120:
  br label %Lorelse_done118
Lorelse_done118:
  %t184 = phi i1 [ true, %Lorelse_check119 ], [ %t183, %Lorelse_merge120 ]
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br label %Landthen_merge121
Landthen_merge121:
  br label %Landthen_done115
Landthen_done115:
  %t187 = phi i1 [ false, %Landthen_check116 ], [ %t186, %Landthen_merge121 ]
  %t188 = zext i1 %t187 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t188
}


; ============================================================
; FUNCTION Lane_Of
  ; [sparrow-http-delivery.adb:68:4]
; ============================================================
define i32 @sparrow__http__delivery__lane_of_s3523142677(ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %table_s12585 = alloca {ptr, ptr}
  %slots_s12586 = alloca {ptr, ptr}
  %found_s12587 = alloca ptr, align 8
  %place_s12588 = alloca i32  ; loop parameter
  %id_s12584 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:69:7]
  ; CONST Table : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__http__delivery__lanes
  store {ptr, ptr} %t5, ptr %table_s12585
  ; [sparrow-http-delivery.adb:70:7]
  ; VAR Slots : {ptr, ptr}
  store {ptr, ptr} zeroinitializer, ptr %slots_s12586  ; default null
  ; [sparrow-http-delivery.adb:71:7]
  ; VAR Found : ptr
  store ptr null, ptr %found_s12587  ; default null
  ; [sparrow-http-delivery.adb:73:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %id_s12584, i64 12  ; field
  %t8 = load i32, ptr %t7  ; .Stream
  %t9 = add i32 0, 0
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check127
Lorelse_check127:
  br i1 %t12, label %Lorelse_done126, label %Lorelse_right125
Lorelse_right125:
  %t13 = load {ptr, ptr}, ptr %table_s12585
  %t14 = inttoptr i64 0 to ptr
  %t16 = extractvalue {ptr, ptr} %t13, 0
  %t15 = icmp eq ptr %t16, %t14
  %t17 = zext i1 %t15 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge128
Lorelse_merge128:
  br label %Lorelse_done126
Lorelse_done126:
  %t19 = phi i1 [ true, %Lorelse_check127 ], [ %t18, %Lorelse_merge128 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check131
Lorelse_check131:
  br i1 %t21, label %Lorelse_done130, label %Lorelse_right129
Lorelse_right129:
  %t23 = getelementptr i8, ptr %id_s12584, i64 0  ; field
  %t24 = load i32, ptr %t23  ; .Reactor
  %t25 = load {ptr, ptr}, ptr %table_s12585
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %t27 = icmp eq ptr %a.data, null
  br i1 %t27, label %L132, label %L133, !prof !0
L132:
  br label %L134
L134:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; access-to-object attribute prefix is null
  unreachable
L133:
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = icmp sge i32 %t24, %a1.first
  %t35 = icmp sle i32 %t24, %a1.last
  %t36 = and i1 %t34, %t35
  %t37 = xor i1 %t36, 1
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Lorelse_merge135
Lorelse_merge135:
  br label %Lorelse_done130
Lorelse_done130:
  %t40 = phi i1 [ true, %Lorelse_check131 ], [ %t39, %Lorelse_merge135 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L136, label %L137  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L136:
  ; [sparrow-http-delivery.adb:74:10]
  ; RETURN from Lane_Of
  %t43 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t43
L137:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-http-delivery.adb:76:7]
  ; ASSIGN Slots :=
  ; apply Table (symbol)
  %t44 = load {ptr, ptr}, ptr %table_s12585
  %a.data.45 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = icmp eq ptr %a.data.45, null
  br i1 %t51, label %L138, label %L139, !prof !0
L138:
  br label %L134  ; access check (null dereference)
L139:
  %t53 = getelementptr i8, ptr %id_s12584, i64 0  ; field
  %t54 = load i32, ptr %t53  ; .Reactor
  %a.last = sext i32 %t54 to i64
  %t56 = sext i32 %a1.first.48 to i64
  %t57 = sext i32 %a1.last.50 to i64
  %index.offset = sub i64 %a.last, %t56  ; index - first
  %t59 = sub i64 %t57, %t56
  %t60 = add i64 %t59, 1
  %t61 = icmp slt i64 %t60, 1
  %index.room = select i1 %t61, i64 0, i64 %t60  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L140, label %L141, !prof !0
L140:
  br label %L134  ; index check failed
L141:
  %t64 = sext i32 %t54 to i64
  %t65 = sext i32 %a1.first.48 to i64
  %elt.offset = sub nsw i64 %t64, %t65  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds {ptr, ptr}, ptr %a.data.45, i64 %elt.offset  ; &A (I)
  %a.elt = load {ptr, ptr}, ptr %a.elt.addr  ; A (I)
  store {ptr, ptr} %a.elt, ptr %slots_s12586  ; assignment
  ; [sparrow-http-delivery.adb:77:7]
  ; IF statement
  ; -- evaluate condition
  %t70 = load {ptr, ptr}, ptr %slots_s12586
  %t71 = inttoptr i64 0 to ptr
  %t73 = extractvalue {ptr, ptr} %t70, 0
  %t72 = icmp eq ptr %t73, %t71
  %t74 = zext i1 %t72 to i8
  %t75 = icmp ne i8 %t74, 0
  br label %Lorelse_check145
Lorelse_check145:
  br i1 %t75, label %Lorelse_done144, label %Lorelse_right143
Lorelse_right143:
  %t77 = getelementptr i8, ptr %id_s12584, i64 4  ; field
  %t78 = load i32, ptr %t77  ; .Slot
  %t79 = load {ptr, ptr}, ptr %slots_s12586
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %t81 = icmp eq ptr %a.data.80, null
  br i1 %t81, label %L146, label %L147, !prof !0
L146:
  br label %L134  ; access-to-object attribute prefix is null
L147:
  %a.bounds.82 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = icmp sge i32 %t78, %a1.first.84
  %t88 = icmp sle i32 %t78, %a1.last.86
  %t89 = and i1 %t87, %t88
  %t90 = xor i1 %t89, 1
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Lorelse_merge148
Lorelse_merge148:
  br label %Lorelse_done144
Lorelse_done144:
  %t93 = phi i1 [ true, %Lorelse_check145 ], [ %t92, %Lorelse_merge148 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L149, label %L150  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L149:
  ; [sparrow-http-delivery.adb:78:10]
  ; RETURN from Lane_Of
  %t96 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t96
L150:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-http-delivery.adb:80:7]
  ; ASSIGN Found :=
  ; apply Slots (symbol)
  %t97 = load {ptr, ptr}, ptr %slots_s12586
  %a.data.98 = extractvalue {ptr, ptr} %t97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = icmp eq ptr %a.data.98, null
  br i1 %t104, label %L151, label %L152, !prof !0
L151:
  br label %L134  ; access check (null dereference)
L152:
  %t106 = getelementptr i8, ptr %id_s12584, i64 4  ; field
  %t107 = load i32, ptr %t106  ; .Slot
  %a.last.108 = sext i32 %t107 to i64
  %t109 = sext i32 %a1.first.101 to i64
  %t110 = sext i32 %a1.last.103 to i64
  %index.offset.111 = sub i64 %a.last.108, %t109  ; index - first
  %t112 = sub i64 %t110, %t109
  %t113 = add i64 %t112, 1
  %t114 = icmp slt i64 %t113, 1
  %index.room.115 = select i1 %t114, i64 0, i64 %t113  ; the elements
  %index.outside.116 = icmp uge i64 %index.offset.111, %index.room.115
  br i1 %index.outside.116, label %L153, label %L154, !prof !0
L153:
  br label %L134  ; index check failed
L154:
  %t117 = sext i32 %t107 to i64
  %t118 = sext i32 %a1.first.101 to i64
  %elt.offset.119 = sub nsw i64 %t117, %t118  ; index - A'FIRST
  %a.elt.addr.120 = getelementptr inbounds ptr, ptr %a.data.98, i64 %elt.offset.119  ; &A (I)
  %a.elt.121 = load atomic volatile ptr, ptr %a.elt.addr.120 seq_cst, align 8  ; A (I)
  store ptr %a.elt.121, ptr %found_s12587  ; assignment
  ; [sparrow-http-delivery.adb:81:7]
  ; IF statement
  ; -- evaluate condition
  %t123 = load ptr, ptr %found_s12587
  %t124 = inttoptr i64 0 to ptr
  %t125 = icmp eq ptr %t123, %t124
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L156, label %L157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L156:
  ; [sparrow-http-delivery.adb:82:10]
  ; RETURN from Lane_Of
  %t128 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t128
L157:
  br label %L155
  ; -- END IF
L155:
  ; [sparrow-http-delivery.adb:84:7]
  ; FOR Place IN  ... LOOP
  ; -- storage for loop parameter Place
  ; -- compute range bounds
  %t129 = load ptr, ptr %found_s12587
  %t130 = icmp eq ptr %t129, null
  br i1 %t130, label %L158, label %L159, !prof !0
L158:
  br label %L134  ; access check (null dereference)
L159:
  %t131 = getelementptr i8, ptr %t129, i64 0  ; field
  ; -- loop.entry: no iteration at all if the range is null
  %Place.range.null = icmp sgt i32 1, 100
  br i1 %Place.range.null, label %L163, label %L160, !prof !5  ; -> loop.exit / loop.init
L160:
  store i32 1, ptr %place_s12588
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L161
L161:
  %t136 = load i32, ptr %place_s12588
  ; [sparrow-http-delivery.adb:85:10]
  ; IF statement
  ; -- evaluate condition
  ; apply NATURAL (type conversion)
  %t137 = load ptr, ptr %found_s12587
  %t138 = icmp eq ptr %t137, null
  br i1 %t138, label %L165, label %L166, !prof !0
L165:
  br label %L134  ; access check (null dereference)
L166:
  %t139 = getelementptr i8, ptr %t137, i64 0  ; field
  %t140 = load i32, ptr %place_s12588
  %index.below.first = icmp slt i32 %t140, 1
  %index.above.last = icmp sgt i32 %t140, 100
  %t143 = or i1 %index.below.first, %index.above.last
  br i1 %t143, label %L167, label %L168, !prof !0
L167:
  br label %L134  ; index check failed
L168:
  %t144 = zext i32 %t140 to i64
  %elt.offset.145 = sub nsw i64 %t144, 1  ; index - A'FIRST
  %a.elt.addr.146 = getelementptr inbounds i32, ptr %t139, i64 %elt.offset.145  ; &A (I)
  %a.elt.147 = load atomic volatile i32, ptr %a.elt.addr.146 seq_cst, align 4  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  %t149 = getelementptr i8, ptr %id_s12584, i64 12  ; field
  %t150 = load i32, ptr %t149  ; .Stream
  %t151 = icmp eq i32 %a.elt.147, %t150
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br i1 %t153, label %L169, label %L170  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L169:
  ; [sparrow-http-delivery.adb:86:13]
  ; RETURN from Lane_Of
  %t154 = load i32, ptr %place_s12588
  %t157 = icmp sge i32 %t154, 0
  %t158 = icmp sle i32 %t154, 2147483647
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L172, label %L171, !prof !1
L171:
  br label %L134  ; bound check
L172:
  ret i32 %t154
L170:
  br label %L164
  ; -- END IF
L164:
  br label %L162
L162:
  %Place.at.last = icmp eq i32 %t136, 100
  br i1 %Place.at.last, label %L163, label %L173  ; -> loop.exit / loop.inc
L173:
  %t161 = add nsw i32 %t136, 1
  store i32 %t161, ptr %place_s12588
  br label %L161
L163:
  ; [sparrow-http-delivery.adb:89:7]
  ; RETURN from Lane_Of
  %t162 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t162
}


; ============================================================
; FUNCTION Register
  ; [sparrow-http-delivery.adb:92:4]
; ============================================================
define i32 @sparrow__http__delivery__register_s3408081469(ptr nonnull readonly nocapture dereferenceable(45) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %item_s12589 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-delivery.adb:93:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i32, ptr @sparrow__http__delivery__endpoint_total
  %t9 = icmp eq i32 %t7, 64
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L177, label %L178  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L177:
  ; [sparrow-http-delivery.adb:94:10]
  ; RAISE program_error
  %t12 = getelementptr [9 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t17 = sext i32 64 to i64
  %t18 = call {ptr, ptr} @__ada_integer_image(i64 %t17)  ; 'IMAGE
  %t19 = getelementptr [20 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %a.data.33 = extractvalue {ptr, ptr} %t18, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %fat.21, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %a.data.39 = extractvalue {ptr, ptr} %fat.21, 0
  %t40 = sext i32 %a1.first to i64
  %t41 = sext i32 %a1.last to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = sext i32 %a1.first.30 to i64
  %t47 = sext i32 %a1.last.32 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = add i64 %t45, %t51
  %t53 = sext i32 %a1.first.36 to i64
  %t54 = sext i32 %a1.last.38 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = add i64 %t52, %t58
  %t60 = icmp eq i64 %t45, 0
  %t61 = select i1 %t60, i32 %a1.first.30, i32 %a1.first  ; result low (null-left → right's low)
  %t62 = icmp eq i64 %t52, 0
  %t63 = select i1 %t62, i32 %a1.first.36, i32 %t61  ; result low (null-left → right's low)
  %t64 = sext i32 %t63 to i64
  %t65 = add i64 %t64, %t59
  %t66 = sub i64 %t65, 1  ; low + total_len - 1
  %t67 = sext i32 %a1.last.38 to i64
  %t68 = select i1 %t62, i64 %t67, i64 %t66  ; result high (null-left → right's high)
  %t69 = icmp ne i64 %t59, 0
  %t71 = sext i32 2147483647 to i64
  %t72 = icmp sgt i64 %t68, %t71
  %t73 = and i1 %t72, %t69  ; upper-bound check (non-null result)
  br i1 %t73, label %L179, label %L180, !prof !0
L179:
  br label %L181
L181:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; catenation result upper bound exceeds index subtype
  unreachable
L180:
  %a.block.bytes = add i64 %t59, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t45, i1 false)
  %t78 = getelementptr i8, ptr %a.data.77, i64 %t45
  call void @llvm.memcpy.p0.p0.i64(ptr %t78, ptr %a.data.33, i64 %t51, i1 false)
  %t79 = add i64 %t45, %t51  ; past operand 2
  %t80 = getelementptr i8, ptr %a.data.77, i64 %t79
  call void @llvm.memcpy.p0.p0.i64(ptr %t80, ptr %a.data.39, i64 %t58, i1 false)
  %t81 = trunc i64 %t68 to i32
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  store i32 %t63, ptr %a1.first.addr.82
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  store i32 %t81, ptr %a1.last.addr.83
  %fat.data.84 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.85 = insertvalue {ptr, ptr} %fat.data.84, ptr %a.bounds.76, 1
  call void @__ada_pend_message({ptr, ptr} %fat.85)
  %t86 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t86)  ; raise statement
  unreachable
L178:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-http-delivery.adb:96:7]
  ; ASSIGN Endpoint_Total :=
  %t87 = load i32, ptr @sparrow__http__delivery__endpoint_total
  %t88 = add i32 0, 1
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t87, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L182, label %L183, !prof !0
L182:
  br label %L181  ; arithmetic overflow
L183:
  %t96 = icmp sge i32 %t91, 0
  %t97 = icmp sle i32 %t91, 2147483647
  %t98 = and i1 %t96, %t97
  br i1 %t98, label %L185, label %L184, !prof !1
L184:
  br label %L181  ; bound check
L185:
  store i32 %t91, ptr @sparrow__http__delivery__endpoint_total  ; assignment
  ; [sparrow-http-delivery.adb:97:7]
  ; ASSIGN indexed/slice :=
  %t100 = load i32, ptr @sparrow__http__delivery__endpoint_total
  %index.below.first = icmp slt i32 %t100, 1
  %index.above.last = icmp sgt i32 %t100, 64
  %t103 = or i1 %index.below.first, %index.above.last
  br i1 %t103, label %L186, label %L187, !prof !0
L186:
  br label %L181  ; index check failed
L187:
  %t104 = zext i32 %t100 to i64
  %elt.offset = sub nsw i64 %t104, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [45 x i8], ptr @sparrow__http__delivery__endpoints, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %item_s12589, i64 45, i1 false)
  ; [sparrow-http-delivery.adb:98:7]
  ; RETURN from Register
  %t109 = load i32, ptr @sparrow__http__delivery__endpoint_total
  %t112 = icmp sge i32 %t109, 1
  %t113 = icmp sle i32 %t109, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L189, label %L188, !prof !1
L188:
  br label %L181  ; bound check
L189:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t109
}


; Protected body: Body_Pipe

; ============================================================
; PROCEDURE Open
  ; [sparrow-http-delivery.adb:107:7]
; ============================================================
define void @sparrow__http__delivery__body_pipe__open_s3593564459(ptr %__po, i32 %p0, i32 %p1) nounwind uwtable {
entry:
  %generation_s12590 = alloca i32
  %stream_s12591 = alloca i32
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  store i32 %p0, ptr %generation_s12590
  store i32 %p1, ptr %stream_s12591
  ; [sparrow-http-delivery.adb:108:10]
  ; ASSIGN First :=
  %t6 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t6, ptr %sparrow__http__delivery__body_pipe__first_s0  ; assignment
  ; [sparrow-http-delivery.adb:109:10]
  ; ASSIGN Length :=
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %sparrow__http__delivery__body_pipe__length_s0  ; assignment
  ; [sparrow-http-delivery.adb:110:10]
  ; ASSIGN Current :=
  ; bound check omitted: the operands confine the value to Pipe_State
  store i8 0, ptr %sparrow__http__delivery__body_pipe__current_s0  ; assignment
  ; [sparrow-http-delivery.adb:111:10]
  ; ASSIGN Why :=
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 499, ptr %sparrow__http__delivery__body_pipe__why_s0  ; assignment
  ; [sparrow-http-delivery.adb:112:10]
  ; ASSIGN Owner :=
  %t14 = load i32, ptr %generation_s12590, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t14, ptr %sparrow__http__delivery__body_pipe__owner_s0  ; assignment
  ; [sparrow-http-delivery.adb:113:10]
  ; ASSIGN Owner_Stream :=
  %t16 = load i32, ptr %stream_s12591, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t16, ptr %sparrow__http__delivery__body_pipe__owner_stream_s0  ; assignment
  ; [sparrow-http-delivery.adb:114:10]
  ; ASSIGN Waiting :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__http__delivery__body_pipe__waiting_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put
  ; [sparrow-http-delivery.adb:117:7]
; ============================================================
define void @sparrow__http__delivery__body_pipe__put_s3758170256(ptr %__po, {ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) {
entry:
  %data_s12592 = alloca {ptr, ptr}
  %room_s12594 = alloca i32
  %start_s12595 = alloca i32
  %upto_s12596 = alloca i32
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  store {ptr, ptr} %p0, ptr %data_s12592
  %taken_s12593 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-delivery.adb:118:10]
  ; CONST Room : i32
  %t7 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t9 = sub nsw i32 65536, %t7  ; wrapping here is erroneous or impossible
  store i32 %t9, ptr %room_s12594
  ; [sparrow-http-delivery.adb:119:10]
  ; CONST Start : i32
  %t10 = load i32, ptr %sparrow__http__delivery__body_pipe__first_s0
  %t11 = add i32 0, 1
  %t13 = sub nsw i32 %t10, %t11  ; wrapping here is erroneous or impossible
  %t14 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t16 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t13, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L194, label %L195, !prof !0
L194:
  br label %L196
L196:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L195:
  %t21 = and i32 %t17, 65535  ; mod a power of two
  %t22 = add i32 0, 1
  %t24 = add nsw i32 %t21, %t22  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t24, ptr %start_s12595
  ; [sparrow-http-delivery.adb:120:10]
  ; VAR Upto : i32
  ; [sparrow-http-delivery.adb:122:10]
  ; ASSIGN Taken :=
  %t26 = load i32, ptr %room_s12594, !range !8
  %t28 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = trunc i64 %t39 to i32
  %t41 = icmp slt i32 %t26, %t40
  %t25 = select i1 %t41, i32 %t26, i32 %t40  ; 'MIN
  %t45 = icmp sge i32 %t25, 0
  %t46 = icmp sle i32 %t25, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L198, label %L197, !prof !1
L197:
  br label %L196  ; bound check
L198:
  store i32 %t25, ptr %taken_s12593  ; assignment
  ; [sparrow-http-delivery.adb:123:10]
  ; ASSIGN Upto :=
  %t49 = load i32, ptr %taken_s12593, !range !8
  %t51 = load i32, ptr %start_s12595, !range !7
  %t53 = sub nsw i32 65536, %t51  ; wrapping here is erroneous or impossible
  %t54 = add i32 0, 1
  %t56 = add nsw i32 %t53, %t54  ; wrapping here is erroneous or impossible
  %t57 = icmp slt i32 %t49, %t56
  %t48 = select i1 %t57, i32 %t49, i32 %t56  ; 'MIN
  %t61 = icmp sge i32 %t48, 0
  %t62 = icmp sle i32 %t48, 2147483647
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L200, label %L199, !prof !1
L199:
  br label %L196  ; bound check
L200:
  store i32 %t48, ptr %upto_s12596  ; assignment
  ; [sparrow-http-delivery.adb:124:10]
  ; ASSIGN indexed/slice :=
  %t65 = load i32, ptr %start_s12595, !range !7
  %t66 = load i32, ptr %start_s12595, !range !7
  %t67 = load i32, ptr %upto_s12596, !range !8
  %t69 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L201, label %L202, !prof !0
L201:
  br label %L196  ; arithmetic overflow
L202:
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t70, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L203, label %L204, !prof !0
L203:
  br label %L196  ; arithmetic overflow
L204:
  %t77 = sext i32 %t65 to i64
  %t78 = sext i32 %t75 to i64
  %t81 = icmp slt i64 %t77, 1
  %t82 = icmp sgt i64 %t77, 65536
  %t83 = or i1 %t81, %t82
  %t84 = icmp slt i64 %t78, 1
  %t85 = or i1 %t83, %t84
  %t86 = icmp sgt i64 %t78, 65536
  %t87 = or i1 %t85, %t86
  %t88 = icmp sle i64 %t77, %t78
  %t89 = and i1 %t87, %t88
  br i1 %t89, label %L205, label %L206, !prof !0
L205:
  br label %L196  ; slice bound outside array
L206:
  %t90 = sub i64 %t77, 1  ; slice start - array low
  %t91 = sext i64 %t77 to i128
  %t92 = sext i64 %t78 to i128
  %t93 = sub i128 %t92, %t91
  %t94 = add i128 %t93, 1
  %t95 = icmp sgt i128 %t91, %t92
  %t96 = select i1 %t95, i128 0, i128 %t94
  %t97 = trunc i128 %t96 to i64
  %t98 = load {ptr, ptr}, ptr %data_s12592
  %a.data = extractvalue {ptr, ptr} %t98, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t106 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds.107 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %t111 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds.112 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %t115 = load i32, ptr %upto_s12596, !range !8
  %t117 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.114, i32 %t115)
  %t118 = extractvalue {i32, i1} %t117, 0
  %t119 = extractvalue {i32, i1} %t117, 1
  br i1 %t119, label %L207, label %L208, !prof !0
L207:
  br label %L196  ; arithmetic overflow
L208:
  %t120 = add i32 0, 1
  %t122 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t118, i32 %t120)
  %t123 = extractvalue {i32, i1} %t122, 0
  %t124 = extractvalue {i32, i1} %t122, 1
  br i1 %t124, label %L209, label %L210, !prof !0
L209:
  br label %L196  ; arithmetic overflow
L210:
  %t125 = sext i32 %a1.first.109 to i64
  %t126 = sext i32 %t123 to i64
  %t127 = sext i32 %a1.first.102 to i64
  %t128 = sext i32 %a1.last.104 to i64
  %t129 = icmp slt i64 %t125, %t127
  %t130 = icmp sgt i64 %t125, %t128
  %t131 = or i1 %t129, %t130
  %t132 = icmp slt i64 %t126, %t127
  %t133 = or i1 %t131, %t132
  %t134 = icmp sgt i64 %t126, %t128
  %t135 = or i1 %t133, %t134
  %t136 = icmp sle i64 %t125, %t126
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L211, label %L212, !prof !0
L211:
  br label %L196  ; slice bound outside array
L212:
  %t138 = sub i64 %t125, %t127  ; slice start - array low
  %t139 = sext i64 %t125 to i128
  %t140 = sext i64 %t126 to i128
  %t141 = sub i128 %t140, %t139
  %t142 = add i128 %t141, 1
  %t143 = icmp sgt i128 %t139, %t140
  %t144 = select i1 %t143, i128 0, i128 %t142
  %t145 = trunc i128 %t144 to i64
  %t146 = icmp ne i64 %t145, %t97
  br i1 %t146, label %L213, label %L214, !prof !0
L213:
  br label %L196  ; length check failed
L214:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %sparrow__http__delivery__body_pipe__ring_s0, i64 %t90  ; &A (component)
  %a.elt.addr.148 = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t138  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.148, i64 %t97, i1 false)
  ; [sparrow-http-delivery.adb:125:10]
  ; ASSIGN indexed/slice :=
  %t150 = add i32 0, 1
  %t151 = load i32, ptr %taken_s12593, !range !8
  %t152 = load i32, ptr %upto_s12596, !range !8
  %t154 = sub nsw i32 %t151, %t152  ; wrapping here is erroneous or impossible
  %t155 = sext i32 %t150 to i64
  %t156 = sext i32 %t154 to i64
  %t159 = icmp slt i64 %t155, 1
  %t160 = icmp sgt i64 %t155, 65536
  %t161 = or i1 %t159, %t160
  %t162 = icmp slt i64 %t156, 1
  %t163 = or i1 %t161, %t162
  %t164 = icmp sgt i64 %t156, 65536
  %t165 = or i1 %t163, %t164
  %t166 = icmp sle i64 %t155, %t156
  %t167 = and i1 %t165, %t166
  br i1 %t167, label %L215, label %L216, !prof !0
L215:
  br label %L196  ; slice bound outside array
L216:
  %t168 = sub i64 %t155, 1  ; slice start - array low
  %t169 = sext i64 %t155 to i128
  %t170 = sext i64 %t156 to i128
  %t171 = sub i128 %t170, %t169
  %t172 = add i128 %t171, 1
  %t173 = icmp sgt i128 %t169, %t170
  %t174 = select i1 %t173, i128 0, i128 %t172
  %t175 = trunc i128 %t174 to i64
  %t176 = load {ptr, ptr}, ptr %data_s12592
  %a.data.177 = extractvalue {ptr, ptr} %t176, 0
  %a.bounds.178 = extractvalue {ptr, ptr} %t176, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t184 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds.185 = extractvalue {ptr, ptr} %t184, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %t188 = load i32, ptr %upto_s12596, !range !8
  %t190 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.187, i32 %t188)
  %t191 = extractvalue {i32, i1} %t190, 0
  %t192 = extractvalue {i32, i1} %t190, 1
  br i1 %t192, label %L217, label %L218, !prof !0
L217:
  br label %L196  ; arithmetic overflow
L218:
  %t194 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds.195 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %t198 = load i32, ptr %taken_s12593, !range !8
  %t200 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.197, i32 %t198)
  %t201 = extractvalue {i32, i1} %t200, 0
  %t202 = extractvalue {i32, i1} %t200, 1
  br i1 %t202, label %L219, label %L220, !prof !0
L219:
  br label %L196  ; arithmetic overflow
L220:
  %t203 = add i32 0, 1
  %t205 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t201, i32 %t203)
  %t206 = extractvalue {i32, i1} %t205, 0
  %t207 = extractvalue {i32, i1} %t205, 1
  br i1 %t207, label %L221, label %L222, !prof !0
L221:
  br label %L196  ; arithmetic overflow
L222:
  %t208 = sext i32 %t191 to i64
  %t209 = sext i32 %t206 to i64
  %t210 = sext i32 %a1.first.180 to i64
  %t211 = sext i32 %a1.last.182 to i64
  %t212 = icmp slt i64 %t208, %t210
  %t213 = icmp sgt i64 %t208, %t211
  %t214 = or i1 %t212, %t213
  %t215 = icmp slt i64 %t209, %t210
  %t216 = or i1 %t214, %t215
  %t217 = icmp sgt i64 %t209, %t211
  %t218 = or i1 %t216, %t217
  %t219 = icmp sle i64 %t208, %t209
  %t220 = and i1 %t218, %t219
  br i1 %t220, label %L223, label %L224, !prof !0
L223:
  br label %L196  ; slice bound outside array
L224:
  %t221 = sub i64 %t208, %t210  ; slice start - array low
  %t222 = sext i64 %t208 to i128
  %t223 = sext i64 %t209 to i128
  %t224 = sub i128 %t223, %t222
  %t225 = add i128 %t224, 1
  %t226 = icmp sgt i128 %t222, %t223
  %t227 = select i1 %t226, i128 0, i128 %t225
  %t228 = trunc i128 %t227 to i64
  %t229 = icmp ne i64 %t228, %t175
  br i1 %t229, label %L225, label %L226, !prof !0
L225:
  br label %L196  ; length check failed
L226:
  %a.elt.addr.230 = getelementptr inbounds [1 x i8], ptr %sparrow__http__delivery__body_pipe__ring_s0, i64 %t168  ; &A (component)
  %a.elt.addr.231 = getelementptr inbounds [1 x i8], ptr %a.data.177, i64 %t221  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.230, ptr %a.elt.addr.231, i64 %t175, i1 false)
  ; [sparrow-http-delivery.adb:126:10]
  ; ASSIGN Length :=
  %t232 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t233 = load i32, ptr %taken_s12593, !range !8
  %t235 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t232, i32 %t233)
  %t236 = extractvalue {i32, i1} %t235, 0
  %t237 = extractvalue {i32, i1} %t235, 1
  br i1 %t237, label %L227, label %L228, !prof !0
L227:
  br label %L196  ; arithmetic overflow
L228:
  %t241 = icmp sge i32 %t236, 0
  %t242 = icmp sle i32 %t236, 2147483647
  %t243 = and i1 %t241, %t242
  br i1 %t243, label %L230, label %L229, !prof !1
L229:
  br label %L196  ; bound check
L230:
  store i32 %t236, ptr %sparrow__http__delivery__body_pipe__length_s0  ; assignment
  ; [sparrow-http-delivery.adb:129:10]
  ; ASSIGN Waiting :=
  %t244 = load i8, ptr %sparrow__http__delivery__body_pipe__waiting_s0
  %t245 = icmp ne i8 %t244, 0
  br label %Lorelse_check233
Lorelse_check233:
  br i1 %t245, label %Lorelse_done232, label %Lorelse_right231
Lorelse_right231:
  %t246 = load i32, ptr %taken_s12593, !range !8
  %t248 = load {ptr, ptr}, ptr %data_s12592
  %a.bounds.249 = extractvalue {ptr, ptr} %t248, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = sext i32 %a1.first.251 to i64
  %t255 = sext i32 %a1.last.253 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %t261 = sext i32 %t246 to i64
  %t260 = icmp slt i64 %t261, %t259
  %t262 = zext i1 %t260 to i8
  %t263 = icmp ne i8 %t262, 0
  br label %Lorelse_merge234
Lorelse_merge234:
  br label %Lorelse_done232
Lorelse_done232:
  %t264 = phi i1 [ true, %Lorelse_check233 ], [ %t263, %Lorelse_merge234 ]
  %t265 = zext i1 %t264 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t265, ptr %sparrow__http__delivery__body_pipe__waiting_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finish
  ; [sparrow-http-delivery.adb:132:7]
; ============================================================
define void @sparrow__http__delivery__body_pipe__finish_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  ; [sparrow-http-delivery.adb:133:10]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i8, ptr %sparrow__http__delivery__body_pipe__current_s0
  %t8 = icmp eq i8 %t6, 0
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L238, label %L239  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L238:
  ; [sparrow-http-delivery.adb:134:13]
  ; ASSIGN Current :=
  ; bound check omitted: the operands confine the value to Pipe_State
  store i8 1, ptr %sparrow__http__delivery__body_pipe__current_s0  ; assignment
  br label %L237
L239:
  br label %L237
  ; -- END IF
L237:
  ret void
}


; ============================================================
; PROCEDURE Break
  ; [sparrow-http-delivery.adb:138:7]
; ============================================================
define void @sparrow__http__delivery__body_pipe__break_s3150650146(ptr %__po, i16 %p0) nounwind uwtable {
entry:
  %status_s12597 = alloca i16
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  store i16 %p0, ptr %status_s12597
  ; [sparrow-http-delivery.adb:139:10]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i8, ptr %sparrow__http__delivery__body_pipe__current_s0
  %t8 = icmp eq i8 %t6, 0
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L243, label %L244  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L243:
  ; [sparrow-http-delivery.adb:140:13]
  ; ASSIGN Current :=
  ; bound check omitted: the operands confine the value to Pipe_State
  store i8 2, ptr %sparrow__http__delivery__body_pipe__current_s0  ; assignment
  ; [sparrow-http-delivery.adb:141:13]
  ; ASSIGN Why :=
  %t13 = load i16, ptr %status_s12597, !range !9
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t13, ptr %sparrow__http__delivery__body_pipe__why_s0  ; assignment
  br label %L242
L244:
  br label %L242
  ; -- END IF
L242:
  ret void
}


; Entry barrier of Take: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @sparrow__http__delivery__body_pipe__take_s12550.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L247
L249:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L248
L247:
  %t9 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t10 = add i32 0, 0
  %t11 = icmp sgt i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check253
Lorelse_check253:
  br i1 %t13, label %Lorelse_done252, label %Lorelse_right251
Lorelse_right251:
  %t14 = load i8, ptr %sparrow__http__delivery__body_pipe__current_s0
  %t16 = icmp ne i8 %t14, 0
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge254
Lorelse_merge254:
  br label %Lorelse_done252
Lorelse_done252:
  %t19 = phi i1 [ true, %Lorelse_check253 ], [ %t18, %Lorelse_merge254 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  ret i1 %t21
L248:
  %t22 = call i64 @__ada_current_exception()
  store i64 %t22, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Take: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @sparrow__http__delivery__body_pipe__take_s12550.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t9 = alloca ptr  ; requeued call, if any
  %generation_s12598 = alloca i64, align 8
  %stream_s12599 = alloca i64, align 8
  %last_s12601 = alloca i64, align 8
  %state_s12602 = alloca i64, align 8
  %status_s12603 = alloca i64, align 8
  %wanted_more_s12604 = alloca i64, align 8
  %t25 = alloca ptr
  %count_s12605 = alloca i32
  %upto_s12606 = alloca i32
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__delivery__body_pipe__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__http__delivery__body_pipe__first_s0 = getelementptr i8, ptr %__po, i64 65584  ; protected component
  %sparrow__http__delivery__body_pipe__length_s0 = getelementptr i8, ptr %__po, i64 65588  ; protected component
  %sparrow__http__delivery__body_pipe__current_s0 = getelementptr i8, ptr %__po, i64 65592  ; protected component
  %sparrow__http__delivery__body_pipe__why_s0 = getelementptr i8, ptr %__po, i64 65593  ; protected component
  %sparrow__http__delivery__body_pipe__owner_s0 = getelementptr i8, ptr %__po, i64 65595  ; protected component
  %sparrow__http__delivery__body_pipe__owner_stream_s0 = getelementptr i8, ptr %__po, i64 65599  ; protected component
  %sparrow__http__delivery__body_pipe__waiting_s0 = getelementptr i8, ptr %__po, i64 65603  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  %t8 = load ptr, ptr %t7
  store ptr null, ptr %t9
  %t10 = getelementptr i64, ptr %t8, i64 0
  %t11 = load i64, ptr %t10
  store i64 %t11, ptr %generation_s12598
  %t12 = getelementptr i64, ptr %t8, i64 1
  %t13 = load i64, ptr %t12
  store i64 %t13, ptr %stream_s12599
  %t14 = getelementptr i64, ptr %t8, i64 2
  %t15 = load i64, ptr %t14
  %into_s12600 = inttoptr i64 %t15 to ptr
  %t16 = getelementptr i64, ptr %t8, i64 3
  %t17 = load i64, ptr %t16
  store i64 %t17, ptr %last_s12601
  %t18 = getelementptr i64, ptr %t8, i64 4
  %t19 = load i64, ptr %t18
  store i64 %t19, ptr %state_s12602
  %t20 = getelementptr i64, ptr %t8, i64 5
  %t21 = load i64, ptr %t20
  store i64 %t21, ptr %status_s12603
  %t22 = getelementptr i64, ptr %t8, i64 6
  %t23 = load i64, ptr %t22
  store i64 %t23, ptr %wanted_more_s12604
  %t24 = call ptr @__ada_master_current()
  store ptr %t24, ptr %t25
  br label %L258
L260:
  %t26 = load ptr, ptr %t25
  call void @__ada_master_unwind(ptr %t26)
  br label %L259
L258:
  ; [sparrow-http-delivery.adb:145:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-delivery.adb:154:10]
  ; VAR Count : i32
  ; [sparrow-http-delivery.adb:155:10]
  ; VAR Upto : i32
  ; [sparrow-http-delivery.adb:157:10]
  ; ASSIGN Wanted_More :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %wanted_more_s12604  ; assignment
  ; [sparrow-http-delivery.adb:158:10]
  ; ASSIGN Status :=
  %t29 = load i16, ptr %sparrow__http__delivery__body_pipe__why_s0
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t29, ptr %status_s12603  ; assignment
  ; [sparrow-http-delivery.adb:159:10]
  ; IF statement
  ; -- evaluate condition
  %t31 = load i32, ptr %generation_s12598
  %t32 = load i32, ptr %sparrow__http__delivery__body_pipe__owner_s0
  %t33 = icmp ne i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_check265
Lorelse_check265:
  br i1 %t35, label %Lorelse_done264, label %Lorelse_right263
Lorelse_right263:
  %t36 = load i32, ptr %stream_s12599
  %t37 = load i32, ptr %sparrow__http__delivery__body_pipe__owner_stream_s0
  %t38 = icmp ne i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_merge266
Lorelse_merge266:
  br label %Lorelse_done264
Lorelse_done264:
  %t41 = phi i1 [ true, %Lorelse_check265 ], [ %t40, %Lorelse_merge266 ]
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check269
Lorelse_check269:
  br i1 %t43, label %Lorelse_done268, label %Lorelse_right267
Lorelse_right267:
  %t44 = load i8, ptr %sparrow__http__delivery__body_pipe__current_s0
  %t46 = icmp eq i8 %t44, 2
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_check272
Landthen_check272:
  br i1 %t48, label %Landthen_right270, label %Landthen_done271
Landthen_right270:
  %t49 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t50 = add i32 0, 0
  %t51 = icmp eq i32 %t49, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge273
Landthen_merge273:
  br label %Landthen_done271
Landthen_done271:
  %t54 = phi i1 [ false, %Landthen_check272 ], [ %t53, %Landthen_merge273 ]
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Lorelse_merge274
Lorelse_merge274:
  br label %Lorelse_done268
Lorelse_done268:
  %t57 = phi i1 [ true, %Lorelse_check269 ], [ %t56, %Lorelse_merge274 ]
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L275, label %L276  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L275:
  ; [sparrow-http-delivery.adb:160:13]
  ; ASSIGN Last :=
  %t61 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t65 = add i32 0, 1
  %t67 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L277, label %L278, !prof !0
L277:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  %t71 = inttoptr i64 %t70 to ptr
  store ptr %t71, ptr @__current_exception  ; arithmetic overflow
  %t72 = load ptr, ptr @__pending_detail
  store ptr %t72, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L278:
  %t76 = icmp sge i32 %t68, 0
  %t77 = icmp sle i32 %t68, 2147483647
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L280, label %L279, !prof !1
L279:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  %t80 = inttoptr i64 %t79 to ptr
  store ptr %t80, ptr @__current_exception  ; bound check
  %t81 = load ptr, ptr @__pending_detail
  store ptr %t81, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L280:
  store i32 %t68, ptr %last_s12601  ; assignment
  ; [sparrow-http-delivery.adb:161:13]
  ; ASSIGN State :=
  ; bound check omitted: the operands confine the value to Pipe_State
  store i8 2, ptr %state_s12602  ; assignment
  ; [sparrow-http-delivery.adb:162:13]
  ; IF statement
  ; -- evaluate condition
  %t84 = load i32, ptr %generation_s12598
  %t85 = load i32, ptr %sparrow__http__delivery__body_pipe__owner_s0
  %t86 = icmp ne i32 %t84, %t85
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br label %Lorelse_check284
Lorelse_check284:
  br i1 %t88, label %Lorelse_done283, label %Lorelse_right282
Lorelse_right282:
  %t89 = load i32, ptr %stream_s12599
  %t90 = load i32, ptr %sparrow__http__delivery__body_pipe__owner_stream_s0
  %t91 = icmp ne i32 %t89, %t90
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br label %Lorelse_merge285
Lorelse_merge285:
  br label %Lorelse_done283
Lorelse_done283:
  %t94 = phi i1 [ true, %Lorelse_check284 ], [ %t93, %Lorelse_merge285 ]
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L286, label %L287  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L286:
  ; [sparrow-http-delivery.adb:163:16]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 499, ptr %status_s12603  ; assignment
  br label %L281
L287:
  br label %L281
  ; -- END IF
L281:
  ; [sparrow-http-delivery.adb:165:13]
  ; RETURN completes accept
  %t99 = getelementptr i64, ptr %t8, i64 3
  %t100 = load i64, ptr %last_s12601
  store i64 %t100, ptr %t99  ; OUT param writeback
  %t101 = getelementptr i64, ptr %t8, i64 4
  %t102 = load i64, ptr %state_s12602
  store i64 %t102, ptr %t101  ; OUT param writeback
  %t103 = getelementptr i64, ptr %t8, i64 5
  %t104 = load i64, ptr %status_s12603
  store i64 %t104, ptr %t103  ; OUT param writeback
  %t105 = getelementptr i64, ptr %t8, i64 6
  %t106 = load i64, ptr %wanted_more_s12604
  store i64 %t106, ptr %t105  ; OUT param writeback
  br label %L257
L276:
  br label %L262
  ; -- END IF
L262:
  ; [sparrow-http-delivery.adb:168:10]
  ; ASSIGN Count :=
  %t108 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t110 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t116 = sext i32 %a1.first.113 to i64
  %t117 = sext i32 %a1.last to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = trunc i64 %t121 to i32
  %t123 = icmp slt i32 %t108, %t122
  %t107 = select i1 %t123, i32 %t108, i32 %t122  ; 'MIN
  %t127 = icmp sge i32 %t107, 0
  %t128 = icmp sle i32 %t107, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L289, label %L288, !prof !1
L288:
  %t130 = ptrtoint ptr @__exc.constraint_error to i64
  %t131 = inttoptr i64 %t130 to ptr
  store ptr %t131, ptr @__current_exception  ; bound check
  %t132 = load ptr, ptr @__pending_detail
  store ptr %t132, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L289:
  store i32 %t107, ptr %count_s12605  ; assignment
  ; [sparrow-http-delivery.adb:169:10]
  ; ASSIGN Upto :=
  %t134 = load i32, ptr %count_s12605
  %t136 = load i32, ptr %sparrow__http__delivery__body_pipe__first_s0
  %t138 = sub nsw i32 65536, %t136  ; wrapping here is erroneous or impossible
  %t139 = add i32 0, 1
  %t141 = add nsw i32 %t138, %t139  ; wrapping here is erroneous or impossible
  %t142 = icmp slt i32 %t134, %t141
  %t133 = select i1 %t142, i32 %t134, i32 %t141  ; 'MIN
  %t146 = icmp sge i32 %t133, 0
  %t147 = icmp sle i32 %t133, 2147483647
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L291, label %L290, !prof !1
L290:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  %t150 = inttoptr i64 %t149 to ptr
  store ptr %t150, ptr @__current_exception  ; bound check
  %t151 = load ptr, ptr @__pending_detail
  store ptr %t151, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L291:
  store i32 %t133, ptr %upto_s12606  ; assignment
  ; [sparrow-http-delivery.adb:170:10]
  ; ASSIGN indexed/slice :=
  %t152 = load {ptr, ptr}, ptr %into_s12600
  %a.data = extractvalue {ptr, ptr} %t152, 0
  %a.bounds.154 = extractvalue {ptr, ptr} %t152, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %t160 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.161 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %t165 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.166 = extractvalue {ptr, ptr} %t165, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %t169 = load i32, ptr %upto_s12606
  %t171 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.168, i32 %t169)
  %t172 = extractvalue {i32, i1} %t171, 0
  %t173 = extractvalue {i32, i1} %t171, 1
  br i1 %t173, label %L292, label %L293, !prof !0
L292:
  %t174 = ptrtoint ptr @__exc.constraint_error to i64
  %t175 = inttoptr i64 %t174 to ptr
  store ptr %t175, ptr @__current_exception  ; arithmetic overflow
  %t176 = load ptr, ptr @__pending_detail
  store ptr %t176, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L293:
  %t177 = add i32 0, 1
  %t179 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t172, i32 %t177)
  %t180 = extractvalue {i32, i1} %t179, 0
  %t181 = extractvalue {i32, i1} %t179, 1
  br i1 %t181, label %L294, label %L295, !prof !0
L294:
  %t182 = ptrtoint ptr @__exc.constraint_error to i64
  %t183 = inttoptr i64 %t182 to ptr
  store ptr %t183, ptr @__current_exception  ; arithmetic overflow
  %t184 = load ptr, ptr @__pending_detail
  store ptr %t184, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L295:
  %t185 = sext i32 %a1.first.163 to i64
  %t186 = sext i32 %t180 to i64
  %t187 = sext i32 %a1.first.156 to i64
  %t188 = sext i32 %a1.last.158 to i64
  %t189 = icmp slt i64 %t185, %t187
  %t190 = icmp sgt i64 %t185, %t188
  %t191 = or i1 %t189, %t190
  %t192 = icmp slt i64 %t186, %t187
  %t193 = or i1 %t191, %t192
  %t194 = icmp sgt i64 %t186, %t188
  %t195 = or i1 %t193, %t194
  %t196 = icmp sle i64 %t185, %t186
  %t197 = and i1 %t195, %t196
  br i1 %t197, label %L296, label %L297, !prof !0
L296:
  %t198 = ptrtoint ptr @__exc.constraint_error to i64
  %t199 = inttoptr i64 %t198 to ptr
  store ptr %t199, ptr @__current_exception  ; slice bound outside array
  %t200 = load ptr, ptr @__pending_detail
  store ptr %t200, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L297:
  %t201 = sub i64 %t185, %t187  ; slice start - array low
  %t202 = sext i64 %t185 to i128
  %t203 = sext i64 %t186 to i128
  %t204 = sub i128 %t203, %t202
  %t205 = add i128 %t204, 1
  %t206 = icmp sgt i128 %t202, %t203
  %t207 = select i1 %t206, i128 0, i128 %t205
  %t208 = trunc i128 %t207 to i64
  %t210 = load i32, ptr %sparrow__http__delivery__body_pipe__first_s0
  %t211 = load i32, ptr %sparrow__http__delivery__body_pipe__first_s0
  %t212 = load i32, ptr %upto_s12606
  %t214 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t211, i32 %t212)
  %t215 = extractvalue {i32, i1} %t214, 0
  %t216 = extractvalue {i32, i1} %t214, 1
  br i1 %t216, label %L298, label %L299, !prof !0
L298:
  %t217 = ptrtoint ptr @__exc.constraint_error to i64
  %t218 = inttoptr i64 %t217 to ptr
  store ptr %t218, ptr @__current_exception  ; arithmetic overflow
  %t219 = load ptr, ptr @__pending_detail
  store ptr %t219, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L299:
  %t220 = add i32 0, 1
  %t222 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t215, i32 %t220)
  %t223 = extractvalue {i32, i1} %t222, 0
  %t224 = extractvalue {i32, i1} %t222, 1
  br i1 %t224, label %L300, label %L301, !prof !0
L300:
  %t225 = ptrtoint ptr @__exc.constraint_error to i64
  %t226 = inttoptr i64 %t225 to ptr
  store ptr %t226, ptr @__current_exception  ; arithmetic overflow
  %t227 = load ptr, ptr @__pending_detail
  store ptr %t227, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L301:
  %t228 = sext i32 %t210 to i64
  %t229 = sext i32 %t223 to i64
  %t232 = icmp slt i64 %t228, 1
  %t233 = icmp sgt i64 %t228, 65536
  %t234 = or i1 %t232, %t233
  %t235 = icmp slt i64 %t229, 1
  %t236 = or i1 %t234, %t235
  %t237 = icmp sgt i64 %t229, 65536
  %t238 = or i1 %t236, %t237
  %t239 = icmp sle i64 %t228, %t229
  %t240 = and i1 %t238, %t239
  br i1 %t240, label %L302, label %L303, !prof !0
L302:
  %t241 = ptrtoint ptr @__exc.constraint_error to i64
  %t242 = inttoptr i64 %t241 to ptr
  store ptr %t242, ptr @__current_exception  ; slice bound outside array
  %t243 = load ptr, ptr @__pending_detail
  store ptr %t243, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L303:
  %t244 = sub i64 %t228, 1  ; slice start - array low
  %t245 = sext i64 %t228 to i128
  %t246 = sext i64 %t229 to i128
  %t247 = sub i128 %t246, %t245
  %t248 = add i128 %t247, 1
  %t249 = icmp sgt i128 %t245, %t246
  %t250 = select i1 %t249, i128 0, i128 %t248
  %t251 = trunc i128 %t250 to i64
  %t252 = icmp ne i64 %t251, %t208
  br i1 %t252, label %L304, label %L305, !prof !0
L304:
  %t253 = ptrtoint ptr @__exc.constraint_error to i64
  %t254 = inttoptr i64 %t253 to ptr
  store ptr %t254, ptr @__current_exception  ; length check failed
  %t255 = load ptr, ptr @__pending_detail
  store ptr %t255, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L305:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t201  ; &A (component)
  %a.elt.addr.257 = getelementptr inbounds [1 x i8], ptr %sparrow__http__delivery__body_pipe__ring_s0, i64 %t244  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.257, i64 %t208, i1 false)
  ; [sparrow-http-delivery.adb:171:10]
  ; ASSIGN indexed/slice :=
  %t258 = load {ptr, ptr}, ptr %into_s12600
  %a.data.259 = extractvalue {ptr, ptr} %t258, 0
  %a.bounds.260 = extractvalue {ptr, ptr} %t258, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t266 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.267 = extractvalue {ptr, ptr} %t266, 1
  %a1.first.addr.268 = getelementptr inbounds i32, ptr %a.bounds.267, i32 0
  %a1.first.269 = load i32, ptr %a1.first.addr.268
  %t270 = load i32, ptr %upto_s12606
  %t272 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.269, i32 %t270)
  %t273 = extractvalue {i32, i1} %t272, 0
  %t274 = extractvalue {i32, i1} %t272, 1
  br i1 %t274, label %L306, label %L307, !prof !0
L306:
  %t275 = ptrtoint ptr @__exc.constraint_error to i64
  %t276 = inttoptr i64 %t275 to ptr
  store ptr %t276, ptr @__current_exception  ; arithmetic overflow
  %t277 = load ptr, ptr @__pending_detail
  store ptr %t277, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L307:
  %t279 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.280 = extractvalue {ptr, ptr} %t279, 1
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.280, i32 0
  %a1.first.282 = load i32, ptr %a1.first.addr.281
  %t283 = load i32, ptr %count_s12605
  %t285 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.282, i32 %t283)
  %t286 = extractvalue {i32, i1} %t285, 0
  %t287 = extractvalue {i32, i1} %t285, 1
  br i1 %t287, label %L308, label %L309, !prof !0
L308:
  %t288 = ptrtoint ptr @__exc.constraint_error to i64
  %t289 = inttoptr i64 %t288 to ptr
  store ptr %t289, ptr @__current_exception  ; arithmetic overflow
  %t290 = load ptr, ptr @__pending_detail
  store ptr %t290, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L309:
  %t291 = add i32 0, 1
  %t293 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t286, i32 %t291)
  %t294 = extractvalue {i32, i1} %t293, 0
  %t295 = extractvalue {i32, i1} %t293, 1
  br i1 %t295, label %L310, label %L311, !prof !0
L310:
  %t296 = ptrtoint ptr @__exc.constraint_error to i64
  %t297 = inttoptr i64 %t296 to ptr
  store ptr %t297, ptr @__current_exception  ; arithmetic overflow
  %t298 = load ptr, ptr @__pending_detail
  store ptr %t298, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L311:
  %t299 = sext i32 %t273 to i64
  %t300 = sext i32 %t294 to i64
  %t301 = sext i32 %a1.first.262 to i64
  %t302 = sext i32 %a1.last.264 to i64
  %t303 = icmp slt i64 %t299, %t301
  %t304 = icmp sgt i64 %t299, %t302
  %t305 = or i1 %t303, %t304
  %t306 = icmp slt i64 %t300, %t301
  %t307 = or i1 %t305, %t306
  %t308 = icmp sgt i64 %t300, %t302
  %t309 = or i1 %t307, %t308
  %t310 = icmp sle i64 %t299, %t300
  %t311 = and i1 %t309, %t310
  br i1 %t311, label %L312, label %L313, !prof !0
L312:
  %t312 = ptrtoint ptr @__exc.constraint_error to i64
  %t313 = inttoptr i64 %t312 to ptr
  store ptr %t313, ptr @__current_exception  ; slice bound outside array
  %t314 = load ptr, ptr @__pending_detail
  store ptr %t314, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L313:
  %t315 = sub i64 %t299, %t301  ; slice start - array low
  %t316 = sext i64 %t299 to i128
  %t317 = sext i64 %t300 to i128
  %t318 = sub i128 %t317, %t316
  %t319 = add i128 %t318, 1
  %t320 = icmp sgt i128 %t316, %t317
  %t321 = select i1 %t320, i128 0, i128 %t319
  %t322 = trunc i128 %t321 to i64
  %t324 = add i32 0, 1
  %t325 = load i32, ptr %count_s12605
  %t326 = load i32, ptr %upto_s12606
  %t328 = sub nsw i32 %t325, %t326  ; wrapping here is erroneous or impossible
  %t329 = sext i32 %t324 to i64
  %t330 = sext i32 %t328 to i64
  %t333 = icmp slt i64 %t329, 1
  %t334 = icmp sgt i64 %t329, 65536
  %t335 = or i1 %t333, %t334
  %t336 = icmp slt i64 %t330, 1
  %t337 = or i1 %t335, %t336
  %t338 = icmp sgt i64 %t330, 65536
  %t339 = or i1 %t337, %t338
  %t340 = icmp sle i64 %t329, %t330
  %t341 = and i1 %t339, %t340
  br i1 %t341, label %L314, label %L315, !prof !0
L314:
  %t342 = ptrtoint ptr @__exc.constraint_error to i64
  %t343 = inttoptr i64 %t342 to ptr
  store ptr %t343, ptr @__current_exception  ; slice bound outside array
  %t344 = load ptr, ptr @__pending_detail
  store ptr %t344, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L315:
  %t345 = sub i64 %t329, 1  ; slice start - array low
  %t346 = sext i64 %t329 to i128
  %t347 = sext i64 %t330 to i128
  %t348 = sub i128 %t347, %t346
  %t349 = add i128 %t348, 1
  %t350 = icmp sgt i128 %t346, %t347
  %t351 = select i1 %t350, i128 0, i128 %t349
  %t352 = trunc i128 %t351 to i64
  %t353 = icmp ne i64 %t352, %t322
  br i1 %t353, label %L316, label %L317, !prof !0
L316:
  %t354 = ptrtoint ptr @__exc.constraint_error to i64
  %t355 = inttoptr i64 %t354 to ptr
  store ptr %t355, ptr @__current_exception  ; length check failed
  %t356 = load ptr, ptr @__pending_detail
  store ptr %t356, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L317:
  %a.elt.addr.357 = getelementptr inbounds [1 x i8], ptr %a.data.259, i64 %t315  ; &A (component)
  %a.elt.addr.358 = getelementptr inbounds [1 x i8], ptr %sparrow__http__delivery__body_pipe__ring_s0, i64 %t345  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.357, ptr %a.elt.addr.358, i64 %t322, i1 false)
  ; [sparrow-http-delivery.adb:172:10]
  ; ASSIGN First :=
  %t359 = load i32, ptr %sparrow__http__delivery__body_pipe__first_s0
  %t360 = add i32 0, 1
  %t362 = sub nsw i32 %t359, %t360  ; wrapping here is erroneous or impossible
  %t363 = load i32, ptr %count_s12605
  %t365 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t362, i32 %t363)
  %t366 = extractvalue {i32, i1} %t365, 0
  %t367 = extractvalue {i32, i1} %t365, 1
  br i1 %t367, label %L318, label %L319, !prof !0
L318:
  %t368 = ptrtoint ptr @__exc.constraint_error to i64
  %t369 = inttoptr i64 %t368 to ptr
  store ptr %t369, ptr @__current_exception  ; arithmetic overflow
  %t370 = load ptr, ptr @__pending_detail
  store ptr %t370, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L319:
  %t372 = and i32 %t366, 65535  ; mod a power of two
  %t373 = add i32 0, 1
  %t375 = add nsw i32 %t372, %t373  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t375, ptr %sparrow__http__delivery__body_pipe__first_s0  ; assignment
  ; [sparrow-http-delivery.adb:173:10]
  ; ASSIGN Length :=
  %t377 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t378 = load i32, ptr %count_s12605
  %t380 = sub nsw i32 %t377, %t378  ; wrapping here is erroneous or impossible
  %t384 = icmp sge i32 %t380, 0
  %t385 = icmp sle i32 %t380, 2147483647
  %t386 = and i1 %t384, %t385
  br i1 %t386, label %L321, label %L320, !prof !1
L320:
  %t387 = ptrtoint ptr @__exc.constraint_error to i64
  %t388 = inttoptr i64 %t387 to ptr
  store ptr %t388, ptr @__current_exception  ; bound check
  %t389 = load ptr, ptr @__pending_detail
  store ptr %t389, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L321:
  store i32 %t380, ptr %sparrow__http__delivery__body_pipe__length_s0  ; assignment
  ; [sparrow-http-delivery.adb:174:10]
  ; ASSIGN Last :=
  %t391 = load {ptr, ptr}, ptr %into_s12600
  %a.bounds.392 = extractvalue {ptr, ptr} %t391, 1
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.392, i32 0
  %a1.first.394 = load i32, ptr %a1.first.addr.393
  %t395 = load i32, ptr %count_s12605
  %t397 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.394, i32 %t395)
  %t398 = extractvalue {i32, i1} %t397, 0
  %t399 = extractvalue {i32, i1} %t397, 1
  br i1 %t399, label %L322, label %L323, !prof !0
L322:
  %t400 = ptrtoint ptr @__exc.constraint_error to i64
  %t401 = inttoptr i64 %t400 to ptr
  store ptr %t401, ptr @__current_exception  ; arithmetic overflow
  %t402 = load ptr, ptr @__pending_detail
  store ptr %t402, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L323:
  %t403 = add i32 0, 1
  %t405 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t398, i32 %t403)
  %t406 = extractvalue {i32, i1} %t405, 0
  %t407 = extractvalue {i32, i1} %t405, 1
  br i1 %t407, label %L324, label %L325, !prof !0
L324:
  %t408 = ptrtoint ptr @__exc.constraint_error to i64
  %t409 = inttoptr i64 %t408 to ptr
  store ptr %t409, ptr @__current_exception  ; arithmetic overflow
  %t410 = load ptr, ptr @__pending_detail
  store ptr %t410, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L325:
  %t414 = icmp sge i32 %t406, 0
  %t415 = icmp sle i32 %t406, 2147483647
  %t416 = and i1 %t414, %t415
  br i1 %t416, label %L327, label %L326, !prof !1
L326:
  %t417 = ptrtoint ptr @__exc.constraint_error to i64
  %t418 = inttoptr i64 %t417 to ptr
  store ptr %t418, ptr @__current_exception  ; bound check
  %t419 = load ptr, ptr @__pending_detail
  store ptr %t419, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L260
L327:
  store i32 %t406, ptr %last_s12601  ; assignment
  ; [sparrow-http-delivery.adb:175:10]
  ; ASSIGN State :=
  ; [sparrow-http-delivery.adb:175:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t420 = load i32, ptr %count_s12605
  %t421 = add i32 0, 0
  %t422 = icmp eq i32 %t420, %t421
  %t423 = zext i1 %t422 to i8
  %t424 = icmp ne i8 %t423, 0
  br i1 %t424, label %L329, label %L330  ; IF expression condition
L329:
  %t425 = load i8, ptr %sparrow__http__delivery__body_pipe__current_s0
  br label %L331
L331:
  br label %L328
L330:
  br label %L332
L332:
  br label %L328
L328:
  %t427 = phi i8 [ %t425, %L331 ], [ 0, %L332 ]
  store i8 %t427, ptr %state_s12602  ; assignment
  ; [sparrow-http-delivery.adb:176:10]
  ; IF statement
  ; -- evaluate condition
  %t429 = load i8, ptr %sparrow__http__delivery__body_pipe__waiting_s0
  %t430 = icmp ne i8 %t429, 0
  br label %Landthen_check336
Landthen_check336:
  br i1 %t430, label %Landthen_right334, label %Landthen_done335
Landthen_right334:
  %t431 = load i32, ptr %sparrow__http__delivery__body_pipe__length_s0
  %t432 = add i32 0, 32768
  %t433 = icmp sle i32 %t431, %t432
  %t434 = zext i1 %t433 to i8
  %t435 = icmp ne i8 %t434, 0
  br label %Landthen_merge337
Landthen_merge337:
  br label %Landthen_done335
Landthen_done335:
  %t436 = phi i1 [ false, %Landthen_check336 ], [ %t435, %Landthen_merge337 ]
  %t437 = zext i1 %t436 to i8
  %t438 = icmp ne i8 %t437, 0
  br i1 %t438, label %L338, label %L339  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L338:
  ; [sparrow-http-delivery.adb:177:13]
  ; ASSIGN Waiting :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__http__delivery__body_pipe__waiting_s0  ; assignment
  ; [sparrow-http-delivery.adb:178:13]
  ; ASSIGN Wanted_More :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %wanted_more_s12604  ; assignment
  br label %L333
L339:
  br label %L333
  ; -- END IF
L333:
  %t443 = getelementptr i64, ptr %t8, i64 3
  %t444 = load i64, ptr %last_s12601
  store i64 %t444, ptr %t443  ; OUT param writeback
  %t445 = getelementptr i64, ptr %t8, i64 4
  %t446 = load i64, ptr %state_s12602
  store i64 %t446, ptr %t445  ; OUT param writeback
  %t447 = getelementptr i64, ptr %t8, i64 5
  %t448 = load i64, ptr %status_s12603
  store i64 %t448, ptr %t447  ; OUT param writeback
  %t449 = getelementptr i64, ptr %t8, i64 6
  %t450 = load i64, ptr %wanted_more_s12604
  store i64 %t450, ptr %t449  ; OUT param writeback
  br label %L257
L259:
  %t451 = call i64 @__ada_current_exception()
  %t451_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t451, ptr %t451_ep  ; bridge exception to caller
  %t452 = call ptr @__ada_message_export()
  %t452_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t452, ptr %t452_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L257:
  %t453 = load ptr, ptr %t9  ; requeued?
  ret ptr %t453
}


; ============================================================
; FUNCTION New_Pipe
  ; [sparrow-http-delivery.adb:185:4]
; ============================================================
define ptr @sparrow__http__delivery__new_pipe_s2246348565() inlinehint {
entry:
  ; [sparrow-http-delivery.adb:185:45]
  ; RETURN from New_Pipe
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__delivery__pipe_access, i64 65608)  ; collection pool
  call void @__ada_prot_init(ptr %t6, ptr null, ptr @__prot.sparrow__http__delivery__body_pipe.entries)
  %t7 = add i32 0, 1
  %t10 = icmp sge i32 %t7, 1
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L343, label %L342, !prof !1
L342:
  br label %L344
L344:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L343:
  %t14 = getelementptr i8, ptr %t6, i64 65584  ; First default
  store i32 %t7, ptr %t14
  %t15 = add i32 0, 0
  %t18 = icmp sge i32 %t15, 0
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L346, label %L345, !prof !1
L345:
  br label %L344  ; bound check
L346:
  %t21 = getelementptr i8, ptr %t6, i64 65588  ; Length default
  store i32 %t15, ptr %t21
  %t23 = getelementptr i8, ptr %t6, i64 65592  ; Current default
  store i8 2, ptr %t23
  %t25 = getelementptr i8, ptr %t6, i64 65593  ; Why default
  store i16 499, ptr %t25
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L348, label %L347, !prof !1
L347:
  br label %L344  ; bound check
L348:
  %t32 = getelementptr i8, ptr %t6, i64 65595  ; Owner default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 0
  %t36 = icmp sge i32 %t33, 0
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L350, label %L349, !prof !1
L349:
  br label %L344  ; bound check
L350:
  %t39 = getelementptr i8, ptr %t6, i64 65599  ; Owner_Stream default
  store i32 %t33, ptr %t39
  %t41 = getelementptr i8, ptr %t6, i64 65603  ; Waiting default
  store i8 0, ptr %t41
  ret ptr %t6
}


; ============================================================
; FUNCTION New_Mailboxes
  ; [sparrow-http-delivery.adb:187:4]
; ============================================================
define {ptr, ptr} @sparrow__http__delivery__new_mailboxes_s2575955394(i32 %p0) inlinehint {
entry:
  %count_s12607 = alloca i32
  %t29 = alloca i64  ; element index
  store i32 %p0, ptr %count_s12607
  ; [sparrow-http-delivery.adb:187:83]
  ; RETURN from New_Mailboxes
  %t6 = load i32, ptr %count_s12607, !range !7
  %t7 = icmp sgt i32 1, %t6
  br i1 %t7, label %L353, label %L354
L354:
  %t10 = icmp sge i32 1, 1
  %t11 = icmp sle i32 1, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L356, label %L355, !prof !1
L355:
  br label %L357
L357:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L356:
  %t16 = icmp sge i32 %t6, 1
  %t17 = icmp sle i32 %t6, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L359, label %L358, !prof !1
L358:
  br label %L357  ; bound check
L359:
  br label %L353
L353:
  %t19 = sext i32 1 to i64
  %t20 = sext i32 %t6 to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = mul i64 %t24, 64  ; * element size
  %t26 = add i64 %t25, 8  ; the bounds lead the elements
  %t27 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__delivery__mailbox_array_access, i64 %t26)  ; collection pool
  %t28 = getelementptr i8, ptr %t27, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t28, i8 0, i64 %t25, i1 false)  ; array defaults
  %t31 = icmp uge i64 0, %t24
  br i1 %t31, label %L363, label %L360, !prof !5  ; -> loop.exit / loop.init
L360:
  store i64 0, ptr %t29
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L361
L361:
  %t33 = load i64, ptr %t29
  %t34 = mul i64 %t33, 64
  %t35 = getelementptr i8, ptr %t28, i64 %t34
  call void @__ada_prot_init(ptr %t35, ptr null, ptr null)
  %t36 = getelementptr i8, ptr %t35, i64 48  ; First
  store ptr null, ptr %t36  ; access default = null
  %t37 = getelementptr i8, ptr %t35, i64 56  ; Last
  store ptr null, ptr %t37  ; access default = null
  br label %L362
L362:
  %t38 = add nuw i64 %t33, 1
  store i64 %t38, ptr %t29
  %t39 = icmp ult i64 %t38, %t24
  br i1 %t39, label %L361, label %L363
L363:
  %a1.first.addr = getelementptr inbounds i32, ptr %t27, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t27, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t27, 1
  ret {ptr, ptr} %fat
}


; Package body elaboration
define void @sparrow__http__delivery___elab() {
entry:
  %t7 = alloca i64  ; element index
  ; elaborate Endpoints
  %t5 = getelementptr i8, ptr @sparrow__http__delivery__endpoints, i64 0
  %t9 = icmp uge i64 0, 64
  br i1 %t9, label %L369, label %L366, !prof !5  ; -> loop.exit / loop.init
L366:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L367
L367:
  %t11 = load i64, ptr %t7
  %t12 = mul i64 %t11, 45
  %t13 = getelementptr i8, ptr %t5, i64 %t12
  %t15 = getelementptr i8, ptr %t13, i64 0  ; State default
  store i64 0, ptr %t15
  %t17 = getelementptr i8, ptr %t13, i64 40  ; Run default
  store i8 1, ptr %t17
  %t18 = add i32 0, 1
  %t21 = icmp sge i32 %t18, 1
  %t22 = icmp sle i32 %t18, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L371, label %L370, !prof !1
L370:
  br label %L372
L372:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L371:
  %t25 = getelementptr i8, ptr %t13, i64 41  ; Max_Message default
  store i32 %t18, ptr %t25
  %t26 = getelementptr i8, ptr %t13, i64 8  ; On_Message
  store {ptr, ptr} zeroinitializer, ptr %t26  ; access default = null
  %t27 = getelementptr i8, ptr %t13, i64 24  ; On_Close
  store {ptr, ptr} zeroinitializer, ptr %t27  ; access default = null
  br label %L368
L368:
  %t28 = add nuw i64 %t11, 1
  store i64 %t28, ptr %t7
  %t29 = icmp ult i64 %t28, 64
  br i1 %t29, label %L367, label %L369
L369:
  store i1 true, ptr @sparrow__http__delivery__free_s3915727076.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__delivery__id_of_s3130228604.elab  ; Id_Of body elaborated
  store i1 true, ptr @sparrow__http__delivery__mailbox__push_s3915727076.elab  ; Push body elaborated
  store i1 true, ptr @sparrow__http__delivery__mailbox__take_all_s3915727076.elab  ; Take_All body elaborated
  store i1 true, ptr @sparrow__http__delivery__post_s3915727076.elab  ; Post body elaborated
  store i1 true, ptr @sparrow__http__delivery__is_live_s3565073231.elab  ; Is_Live body elaborated
  store i1 true, ptr @sparrow__http__delivery__lane_of_s3523142677.elab  ; Lane_Of body elaborated
  store i1 true, ptr @sparrow__http__delivery__register_s3408081469.elab  ; Register body elaborated
  store i1 true, ptr @sparrow__http__delivery__body_pipe__open_s3593564459.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__http__delivery__body_pipe__put_s3758170256.elab  ; Put body elaborated
  store i1 true, ptr @sparrow__http__delivery__body_pipe__finish_s3825267641.elab  ; Finish body elaborated
  store i1 true, ptr @sparrow__http__delivery__body_pipe__break_s3150650146.elab  ; Break body elaborated
  store i1 true, ptr @sparrow__http__delivery__new_pipe_s2246348565.elab  ; New_Pipe body elaborated
  store i1 true, ptr @sparrow__http__delivery__new_mailboxes_s2575955394.elab  ; New_Mailboxes body elaborated
  store i1 true, ptr @sparrow__http__delivery.elab  ; Delivery body elaborated
  ret void
}


; String constants
@sparrow__http__delivery.elab = linkonce_odr global i1 false
@sparrow__http__delivery__free_s3915727076.elab = linkonce_odr global i1 false
@sparrow__http__delivery__id_of_s3130228604.elab = linkonce_odr global i1 false
@sparrow__http__delivery__mailbox__push_s3915727076.elab = linkonce_odr global i1 false
@sparrow__http__delivery__mailbox__take_all_s3915727076.elab = linkonce_odr global i1 false
@sparrow__http__delivery__new_mailboxes_s2575955394.elab = linkonce_odr global i1 false
@sparrow__http__delivery__post_s3915727076.elab = linkonce_odr global i1 false
@sparrow__http__delivery__is_live_s3565073231.elab = linkonce_odr global i1 false
@sparrow__http__delivery__register_s3408081469.elab = linkonce_odr global i1 false
@__prot.sparrow__http__delivery__body_pipe.entries = internal constant [1 x { ptr, ptr }] [{ ptr, ptr } { ptr @sparrow__http__delivery__body_pipe__take_s12550.bar, ptr @sparrow__http__delivery__body_pipe__take_s12550.ent }]
@sparrow__http__delivery__body_pipe__open_s3593564459.elab = linkonce_odr global i1 false
@sparrow__http__delivery__body_pipe__put_s3758170256.elab = linkonce_odr global i1 false
@sparrow__http__delivery__body_pipe__finish_s3825267641.elab = linkonce_odr global i1 false
@sparrow__http__delivery__body_pipe__break_s3150650146.elab = linkonce_odr global i1 false
@sparrow__http__delivery__new_pipe_s2246348565.elab = linkonce_odr global i1 false
@sparrow__http__delivery__lane_of_s3523142677.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__delivery__job_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__delivery__job_access
@.str1 = private unnamed_addr constant [9 x i8] c"more than", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [20 x i8] c" WebSocket endpoints", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@__ada_pool.sparrow__http__delivery__pipe_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__delivery__pipe_access
@__ada_pool.sparrow__http__delivery__mailbox_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__delivery__mailbox_array_access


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
  br i1 %stack.fits, label %L766, label %L765, !prof !1  ; stack extent probe
L765:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L766
L766:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L768, label %L767, !prof !1
L767:
  br label %L769
L769:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L768:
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
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__free_s4078500789(ptr nonnull dereferenceable(51))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare i8 @sparrow__io__events__is_open_s2185952772(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
declare void @sparrow__io__events__signal_s3294666273(ptr nonnull readonly dereferenceable(16))  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i16 100, i16 600}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
