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
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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
; a Finalize that propagated leaves its mark here; the finalization
; that invoked it carries on, and turns the mark into PROGRAM_ERROR
; once every object it owes has been finalized
@__finalize_failed = linkonce_odr thread_local(initialexec) global i8 0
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

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; External Ada subprogram declarations
declare i8 @sparrow__os__has_variable_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__os__processor_count_s2162345698()
declare {ptr, ptr} @sparrow__os__error_message_s4000210170(i32)
declare void @sparrow__os__write_error_s2428157781({ptr, ptr})
declare void @sparrow__os__quit_s2701081346(i32)
declare i8 @sparrow__os__exists_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_directory_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_file_s3862502820({ptr, ptr})
declare i64 @sparrow__os__size_s3864825756({ptr, ptr})
declare i64 @sparrow__os__modified_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__os__rename_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__os__delete_file_s2428157781({ptr, ptr})
declare void @sparrow__os__create_path_s2428157781({ptr, ptr})
declare {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr})
declare i32 @sparrow__os__read_part_s4114207478({ptr, ptr}, i64, i64, i32)
declare void @sparrow__os__copy_file_s4156967407({ptr, ptr}, {ptr, ptr})
@sparrow__os__no_file = external global ptr
declare i32 @sparrow__os__create_file_s2476084859({ptr, ptr})
declare i8 @sparrow__os__is_open_s3577344920(ptr nonnull readonly dereferenceable(4))
declare void @sparrow__os__write_file_s4245399271(ptr nonnull readonly dereferenceable(4), {ptr, ptr})
declare void @sparrow__os__close_file_s2526518331(ptr nonnull dereferenceable(4))
declare i64 @sparrow__os__monotonic_s2385909576()
declare i64 @sparrow__os__unix_nanoseconds_s2187272380()
declare i64 @sparrow__os__unix_seconds_s2187272380()
declare i64 @sparrow__os__fetch_add_s2506649125(ptr, i64, i32, i32)
declare void @sparrow__os__add_s2912189042(ptr, i64, i32, i32)
declare void @sparrow__os__store_s2912189042(ptr, i64, i32, i32)
declare i64 @sparrow__os__load_s2570083880(ptr, i32, i32)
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
; FUNCTION Kind_Of
  ; [sparrow-templates.ads:58:4]
; ============================================================
define i8 @sparrow__templates__kind_of_s3282852989(ptr nonnull readonly dereferenceable(76) %p0, i32 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %within_s12081 = alloca i32
  %name_s12082 = alloca {ptr, ptr}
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
  %this_s12080 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12081
  store {ptr, ptr} %p2, ptr %name_s12082
  ; [sparrow-templates.ads:59:23]
  ; RETURN from Kind_Of
  %t6 = getelementptr i8, ptr %this_s12080, i64 12  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .On_Kind_Of
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L4:
  %t13 = getelementptr i8, ptr %this_s12080, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Context
  %t15 = load i32, ptr %within_s12081, !range !7
  %t16 = load {ptr, ptr}, ptr %name_s12082
  %t17 = call i8 %a.data(ptr %a.bounds, i64 %t14, i32 %t15, {ptr, ptr} %t16)
  ; bound check omitted: the operands confine the value to Value_Kind
  ret i8 %t17
}


; ============================================================
; FUNCTION Item_Count
  ; [sparrow-templates.ads:60:4]
; ============================================================
define i32 @sparrow__templates__item_count_s2814121982(ptr nonnull readonly dereferenceable(76) %p0, i32 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %within_s12085 = alloca i32
  %name_s12086 = alloca {ptr, ptr}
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
  %this_s12084 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12085
  store {ptr, ptr} %p2, ptr %name_s12086
  ; [sparrow-templates.ads:61:26]
  ; RETURN from Item_Count
  %t6 = getelementptr i8, ptr %this_s12084, i64 44  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .On_Item_Count
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L9:
  %t13 = getelementptr i8, ptr %this_s12084, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Context
  %t15 = load i32, ptr %within_s12085, !range !7
  %t16 = load {ptr, ptr}, ptr %name_s12086
  %t17 = call i32 %a.data(ptr %a.bounds, i64 %t14, i32 %t15, {ptr, ptr} %t16)
  ret i32 %t17
}


; ============================================================
; FUNCTION Item
  ; [sparrow-templates.ads:62:4]
; ============================================================
define i32 @sparrow__templates__item_s3723910168(ptr nonnull readonly dereferenceable(76) %p0, i32 %p1, {ptr, ptr} %p2, i32 %p3) inlinehint {
entry:
  %within_s12089 = alloca i32
  %name_s12090 = alloca {ptr, ptr}
  %index_s12091 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L12
L12:
  %this_s12088 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12089
  store {ptr, ptr} %p2, ptr %name_s12090
  store i32 %p3, ptr %index_s12091
  ; [sparrow-templates.ads:63:20]
  ; RETURN from Item
  %t6 = getelementptr i8, ptr %this_s12088, i64 60  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .On_Item
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L13, label %L14, !prof !0
L13:
  br label %L15
L15:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L14:
  %t13 = getelementptr i8, ptr %this_s12088, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Context
  %t15 = load i32, ptr %within_s12089, !range !7
  %t16 = load {ptr, ptr}, ptr %name_s12090
  %t17 = load i32, ptr %index_s12091
  %t18 = call i32 %a.data(ptr %a.bounds, i64 %t14, i32 %t15, {ptr, ptr} %t16, i32 %t17)
  ; bound check omitted: the operands confine the value to Scope
  ret i32 %t18
}

  ; [sparrow-templates.ads:114:4]
  ; CONST Max_Partial_Depth : i32

; ============================================================
; PROCEDURE Append_Value
  ; [sparrow-templates.adb:12:4]
; ============================================================
define void @sparrow__templates__append_value_s3560443373(ptr nonnull readonly dereferenceable(76) %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %within_s12127 = alloca i32
  %name_s12128 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L17, label %L16, !prof !1  ; stack extent probe
L16:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L17
L17:
  %this_s12126 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %within_s12127
  store {ptr, ptr} %p2, ptr %name_s12128
  %to_s12129 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-templates.adb:13:7]
  %t6 = getelementptr i8, ptr %this_s12126, i64 28  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .On_Append_Value
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %t10 = icmp eq ptr %a.data, null
  br i1 %t10, label %L18, label %L19, !prof !0
L18:
  br label %L20
L20:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; access check (null dereference)
  unreachable
L19:
  %t13 = getelementptr i8, ptr %this_s12126, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Context
  %t15 = load i32, ptr %within_s12127, !range !7
  %t16 = load {ptr, ptr}, ptr %name_s12128
  call void %a.data(ptr %a.bounds, i64 %t14, i32 %t15, {ptr, ptr} %t16, ptr %to_s12129)
  ret void
}

  ; [sparrow-templates.adb:20:4]
  ; CONST Max_Section_Depth : i32
  ; [sparrow-templates.adb:21:4]
  ; CONST Max_Stack_Depth : i32

; ============================================================
; PROCEDURE Add_Operation
  ; [sparrow-templates.adb:26:4]
; ============================================================
define void @sparrow__templates__add_operation_s3050956520(ptr nonnull noalias dereferenceable(40) %p0, ptr nonnull readonly nocapture dereferenceable(13) %p1) {
entry:
  %larger_s12147 = alloca {ptr, ptr}
  %t78 = alloca i64  ; element index
  %this_s12145 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12146 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-templates.adb:27:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Operations
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check26
Lorelse_check26:
  br i1 %t12, label %Lorelse_done25, label %Lorelse_right24
Lorelse_right24:
  %t14 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t15 = load i32, ptr %t14  ; .Operation_Total
  %t18 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t19 = load {ptr, ptr}, ptr %t18  ; .Operations
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L27, label %L28, !prof !0
L27:
  br label %L29
L29:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access-to-object attribute prefix is null
  unreachable
L28:
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = icmp eq i32 %t15, %a1.last
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_merge30
Lorelse_merge30:
  br label %Lorelse_done25
Lorelse_done25:
  %t29 = phi i1 [ true, %Lorelse_check26 ], [ %t28, %Lorelse_merge30 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L31, label %L32  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L31:
  ; [sparrow-templates.adb:28:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:29:13]
  ; CONST Larger : {ptr, ptr}
  ; [sparrow-templates.adb:30:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t34 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t35 = load {ptr, ptr}, ptr %t34  ; .Operations
  %t36 = inttoptr i64 0 to ptr
  %t38 = extractvalue {ptr, ptr} %t35, 0
  %t37 = icmp eq ptr %t38, %t36
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L34, label %L35  ; IF expression condition
L34:
  %t41 = add i32 0, 64
  br label %L36
L36:
  br label %L33
L35:
  %t42 = add i32 0, 2
  %t45 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t46 = load {ptr, ptr}, ptr %t45  ; .Operations
  %a.data.47 = extractvalue {ptr, ptr} %t46, 0
  %t48 = icmp eq ptr %a.data.47, null
  br i1 %t48, label %L37, label %L38, !prof !0
L37:
  br label %L29  ; access-to-object attribute prefix is null
L38:
  %a.bounds.49 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t53 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t42, i32 %a1.last.51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L39, label %L40, !prof !0
L39:
  br label %L29  ; arithmetic overflow
L40:
  br label %L41
L41:
  br label %L33
L33:
  %t56 = phi i32 [ %t41, %L36 ], [ %t54, %L41 ]
  %t57 = icmp sgt i32 1, %t56
  br i1 %t57, label %L42, label %L43
L43:
  %t60 = icmp sge i32 1, 1
  %t61 = icmp sle i32 1, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L45, label %L44, !prof !1
L44:
  br label %L29  ; bound check
L45:
  %t65 = icmp sge i32 %t56, 1
  %t66 = icmp sle i32 %t56, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L47, label %L46, !prof !1
L46:
  br label %L29  ; bound check
L47:
  br label %L42
L42:
  %t68 = sext i32 1 to i64
  %t69 = sext i32 %t56 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 13  ; * element size
  %t75 = add i64 %t74, 8  ; the bounds lead the elements
  %t76 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__templates__operation_list_access, i64 %t75)  ; collection pool
  %t77 = getelementptr i8, ptr %t76, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t77, i8 0, i64 %t74, i1 false)  ; array defaults
  %t80 = icmp uge i64 0, %t73
  br i1 %t80, label %L51, label %L48, !prof !5  ; -> loop.exit / loop.init
L48:
  store i64 0, ptr %t78
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L49
L49:
  %t82 = load i64, ptr %t78
  %t83 = mul i64 %t82, 13
  %t84 = getelementptr i8, ptr %t77, i64 %t83
  %t86 = getelementptr i8, ptr %t84, i64 0  ; Kind default
  store i8 0, ptr %t86
  %t87 = add i32 0, 1
  %t90 = icmp sge i32 %t87, 1
  %t91 = icmp sle i32 %t87, 2147483647
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L53, label %L52, !prof !1
L52:
  br label %L29  ; bound check
L53:
  %t93 = getelementptr i8, ptr %t84, i64 1  ; First default
  store i32 %t87, ptr %t93
  %t94 = add i32 0, 0
  %t97 = icmp sge i32 %t94, 0
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L55, label %L54, !prof !1
L54:
  br label %L29  ; bound check
L55:
  %t100 = getelementptr i8, ptr %t84, i64 5  ; Last default
  store i32 %t94, ptr %t100
  %t101 = add i32 0, 0
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L57, label %L56, !prof !1
L56:
  br label %L29  ; bound check
L57:
  %t107 = getelementptr i8, ptr %t84, i64 9  ; Partner default
  store i32 %t101, ptr %t107
  br label %L50
L50:
  %t108 = add nuw i64 %t82, 1
  store i64 %t108, ptr %t78
  %t109 = icmp ult i64 %t108, %t73
  br i1 %t109, label %L49, label %L51
L51:
  %a1.first.addr = getelementptr inbounds i32, ptr %t76, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %t76, i32 1
  store i32 %t56, ptr %a1.last.addr.111
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t77, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t76, 1
  store {ptr, ptr} %fat, ptr %larger_s12147
  ; [sparrow-templates.adb:32:13]
  ; IF statement
  ; -- evaluate condition
  %t115 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t116 = load {ptr, ptr}, ptr %t115  ; .Operations
  %t117 = inttoptr i64 0 to ptr
  %t119 = extractvalue {ptr, ptr} %t116, 0
  %t118 = icmp ne ptr %t119, %t117
  %t120 = zext i1 %t118 to i8
  %t121 = icmp ne i8 %t120, 0
  br i1 %t121, label %L59, label %L60  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L59:
  ; [sparrow-templates.adb:33:16]
  ; ASSIGN indexed/slice :=
  %t122 = load {ptr, ptr}, ptr %larger_s12147
  %a.data.123 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.124 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first = load i32, ptr %a1.first.addr.125
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.124, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t129 = icmp eq ptr %a.data.123, null
  br i1 %t129, label %L61, label %L62, !prof !0
L61:
  br label %L29  ; access check (null dereference)
L62:
  %t130 = add i32 0, 1
  %t132 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t133 = load i32, ptr %t132  ; .Operation_Total
  %t134 = sext i32 %t130 to i64
  %t135 = sext i32 %t133 to i64
  %t136 = sext i32 %a1.first to i64
  %t137 = sext i32 %a1.last.128 to i64
  %t138 = icmp slt i64 %t134, %t136
  %t139 = icmp sgt i64 %t134, %t137
  %t140 = or i1 %t138, %t139
  %t141 = icmp slt i64 %t135, %t136
  %t142 = or i1 %t140, %t141
  %t143 = icmp sgt i64 %t135, %t137
  %t144 = or i1 %t142, %t143
  %t145 = icmp sle i64 %t134, %t135
  %t146 = and i1 %t144, %t145
  br i1 %t146, label %L63, label %L64, !prof !0
L63:
  br label %L29  ; slice bound outside array
L64:
  %t147 = sub i64 %t134, %t136  ; slice start - array low
  %t148 = sext i64 %t134 to i128
  %t149 = sext i64 %t135 to i128
  %t150 = sub i128 %t149, %t148
  %t151 = add i128 %t150, 1
  %t152 = icmp sgt i128 %t148, %t149
  %t153 = select i1 %t152, i128 0, i128 %t151
  %t154 = trunc i128 %t153 to i64
  %t156 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t157 = load {ptr, ptr}, ptr %t156  ; .Operations
  %a.data.158 = extractvalue {ptr, ptr} %t157, 0
  %a.bounds.159 = extractvalue {ptr, ptr} %t157, 1
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first.161 = load i32, ptr %a1.first.addr.160
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t164 = icmp eq ptr %a.data.158, null
  br i1 %t164, label %L65, label %L66, !prof !0
L65:
  br label %L29  ; access check (null dereference)
L66:
  %t165 = add i32 0, 1
  %t167 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t168 = load i32, ptr %t167  ; .Operation_Total
  %t169 = sext i32 %t165 to i64
  %t170 = sext i32 %t168 to i64
  %t171 = sext i32 %a1.first.161 to i64
  %t172 = sext i32 %a1.last.163 to i64
  %t173 = icmp slt i64 %t169, %t171
  %t174 = icmp sgt i64 %t169, %t172
  %t175 = or i1 %t173, %t174
  %t176 = icmp slt i64 %t170, %t171
  %t177 = or i1 %t175, %t176
  %t178 = icmp sgt i64 %t170, %t172
  %t179 = or i1 %t177, %t178
  %t180 = icmp sle i64 %t169, %t170
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L67, label %L68, !prof !0
L67:
  br label %L29  ; slice bound outside array
L68:
  %t182 = sub i64 %t169, %t171  ; slice start - array low
  %t183 = sext i64 %t169 to i128
  %t184 = sext i64 %t170 to i128
  %t185 = sub i128 %t184, %t183
  %t186 = add i128 %t185, 1
  %t187 = icmp sgt i128 %t183, %t184
  %t188 = select i1 %t187, i128 0, i128 %t186
  %t189 = trunc i128 %t188 to i64
  %t190 = icmp ne i64 %t189, %t154
  br i1 %t190, label %L69, label %L70, !prof !0
L69:
  br label %L29  ; length check failed
L70:
  %a.elt.addr = getelementptr inbounds [13 x i8], ptr %a.data.123, i64 %t147  ; &A (component)
  %a.elt.addr.192 = getelementptr inbounds [13 x i8], ptr %a.data.158, i64 %t182  ; &A (component)
  %t193 = mul i64 %t154, 13  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.192, i64 %t193, i1 false)
  ; [sparrow-templates.adb:34:16]
  ; CALL Free
  ; apply Free (procedure)
  %t195 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.196 = load {ptr, ptr}, ptr %t195
  %a.data.197 = extractvalue {ptr, ptr} %fat.196, 0
  %t198 = icmp eq ptr %a.data.197, null
  br i1 %t198, label %L71, label %L72
L72:
  %a.bounds.199 = extractvalue {ptr, ptr} %fat.196, 1
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.199, i32 0
  %a1.first.201 = load i32, ptr %a1.first.addr.200
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.199, i32 1
  %a1.last.203 = load i32, ptr %a1.last.addr.202
  %t204 = sext i32 %a1.first.201 to i64
  %t205 = sext i32 %a1.last.203 to i64
  %t206 = sub i64 %t205, %t204
  %t207 = add i64 %t206, 1
  %t208 = icmp sgt i64 %t204, %t205
  %t209 = select i1 %t208, i64 0, i64 %t207
  %t210 = icmp slt i64 %t209, 0
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t212 = mul i64 %t211, 13  ; * element size
  %t213 = add i64 %t212, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__operation_list_access, ptr %a.bounds.199, i64 %t213)
  br label %L71
L71:
  store {ptr, ptr} zeroinitializer, ptr %t195
  br label %L58
L60:
  br label %L58
  ; -- END IF
L58:
  ; [sparrow-templates.adb:36:13]
  ; ASSIGN .Operations :=
  %t215 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t216 = load {ptr, ptr}, ptr %larger_s12147
  store {ptr, ptr} %t216, ptr %t215  ; assignment
  br label %L23
L32:
  br label %L23
  ; -- END IF
L23:
  ; [sparrow-templates.adb:39:7]
  ; ASSIGN .Operation_Total :=
  %t218 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t220 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t221 = load i32, ptr %t220  ; .Operation_Total
  %t222 = add i32 0, 1
  %t224 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t221, i32 %t222)
  %t225 = extractvalue {i32, i1} %t224, 0
  %t226 = extractvalue {i32, i1} %t224, 1
  br i1 %t226, label %L73, label %L74, !prof !0
L73:
  br label %L29  ; arithmetic overflow
L74:
  %t229 = icmp sge i32 %t225, 0
  %t230 = icmp sle i32 %t225, 2147483647
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L76, label %L75, !prof !1
L75:
  br label %L29  ; bound check
L76:
  store i32 %t225, ptr %t218  ; assignment
  ; [sparrow-templates.adb:40:7]
  ; ASSIGN indexed/slice :=
  %t233 = getelementptr i8, ptr %this_s12145, i64 16  ; field
  %t234 = load {ptr, ptr}, ptr %t233  ; .Operations
  %a.data.235 = extractvalue {ptr, ptr} %t234, 0
  %a.bounds.236 = extractvalue {ptr, ptr} %t234, 1
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 0
  %a1.first.238 = load i32, ptr %a1.first.addr.237
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.236, i32 1
  %a1.last.240 = load i32, ptr %a1.last.addr.239
  %t241 = icmp eq ptr %a.data.235, null
  br i1 %t241, label %L77, label %L78, !prof !0
L77:
  br label %L29  ; access check (null dereference)
L78:
  %t243 = getelementptr i8, ptr %this_s12145, i64 32  ; field
  %t244 = load i32, ptr %t243  ; .Operation_Total
  %a.last = sext i32 %t244 to i64
  %t246 = sext i32 %a1.first.238 to i64
  %t247 = sext i32 %a1.last.240 to i64
  %index.offset = sub i64 %a.last, %t246  ; index - first
  %t249 = sub i64 %t247, %t246
  %t250 = add i64 %t249, 1
  %t251 = icmp slt i64 %t250, 1
  %index.room = select i1 %t251, i64 0, i64 %t250  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L79, label %L80, !prof !0
L79:
  br label %L29  ; index check failed
L80:
  %t254 = sext i32 %t244 to i64
  %t255 = sext i32 %a1.first.238 to i64
  %elt.offset = sub nsw i64 %t254, %t255  ; index - A'FIRST
  %a.elt.addr.257 = getelementptr inbounds [13 x i8], ptr %a.data.235, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.257, ptr %item_s12146, i64 13, i1 false)
  ret void
}


; ============================================================
; FUNCTION Is_Blank
  ; [sparrow-templates.adb:43:4]
; ============================================================
define i8 @sparrow__templates__is_blank_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s12149 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %symbol_s12149
  ; [sparrow-templates.adb:43:64]
  ; RETURN from Is_Blank
  %t5 = load i8, ptr %symbol_s12149
  store i1 true, ptr %t6
  %t7 = add i8 0, 32
  %t8 = icmp eq i8 %t5, %t7
  %t9 = xor i1 %t8, 1
  %t10 = load i1, ptr %t6
  %t11 = and i1 %t10, %t9
  store i1 %t11, ptr %t6
  %t12 = load i1, ptr %t6
  br i1 %t12, label %L84, label %L83  ; try the next choice while none has matched
L84:
  %t14 = icmp eq i8 %t5, 9
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t6
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t6
  br label %L83
L83:
  %t18 = load i1, ptr %t6
  %t19 = xor i1 %t18, 1
  %t20 = zext i1 %t19 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t20
}


; ============================================================
; PROCEDURE Compile
  ; [sparrow-templates.adb:45:4]
; ============================================================
define void @sparrow__templates__compile_s3604467084(ptr nonnull dereferenceable(40) %p0, {ptr, ptr} %p1, ptr nonnull dereferenceable(1) %p2) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %source_s12151 = alloca {ptr, ptr}
  %open_sections_s12153 = alloca [100 x i32]
  %open_tags_s12154 = alloca [100 x i32]
  %open_total_s12155 = alloca i32
  %position_s12156 = alloca i32
  %literal_first_s12157 = alloca i32
  %s__renamed_addr_s12163 = alloca ptr  ; renamed address slot
  %t137 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t220 = alloca i1  ; whether the elements agree
  %tag_first_s12165 = alloca i32
  %triple_s12166 = alloca i8, align 4
  %closing_s12167 = alloca {ptr, ptr}
  %a.bounds.slot.317 = alloca [2 x i32]  ; bounds for 1 dims
  %inner_s12168 = alloca i32
  %tag_last_s12169 = alloca i32
  %sigil_s12170 = alloca i8, align 2
  %kind_s12171 = alloca i8
  %name_first_s12172 = alloca i32
  %name_last_s12173 = alloca i32
  %standalone_s12174 = alloca i8, align 4
  %line_first_s12175 = alloca i32
  %after_s12176 = alloca i32
  %scan_s12177 = alloca i32  ; loop parameter
  %a.bounds.slot.422 = alloca [2 x i32]  ; bounds for 1 dims
  %t456 = alloca i1  ; whether the elements agree
  %t571 = alloca i1  ; membership choices
  %t929 = alloca i1  ; membership choices
  %t1215 = alloca [13 x i8]  ; record aggregate
  %a.bounds.slot.1358 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1384 = alloca [2 x i32]  ; bounds for 1 dims
  %t1417 = alloca i1  ; whether the elements agree
  %t1430 = alloca [13 x i8]  ; record aggregate
  %t1496 = alloca [13 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L86, label %L85, !prof !1  ; stack extent probe
L85:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L86
L86:
  ; Frame for nested function access
  %this_s12150 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  store {ptr, ptr} %p1, ptr %source_s12151
  %valid_s12152 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 40
  store ptr %p2, ptr %t6
  ; [sparrow-templates.adb:46:7]
  ; VAR Open_Sections : ptr
  ; [sparrow-templates.adb:47:7]
  ; VAR Open_Tags : ptr
  ; [sparrow-templates.adb:48:7]
  ; VAR Open_Total : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %open_total_s12155
  ; [sparrow-templates.adb:49:7]
  ; VAR Position : i32
  ; [sparrow-templates.adb:50:7]
  ; VAR Literal_First : i32
  store i1 true, ptr @refuse_s12158.elab  ; Refuse body elaborated
  store i1 true, ptr @add_literal_s12160.elab  ; Add_Literal body elaborated
  ; [sparrow-templates.adb:66:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__templates__free_s3133166999(ptr %this_s12150)
  ; [sparrow-templates.adb:67:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12152  ; assignment
  ; [sparrow-templates.adb:68:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Valid_Utf8 (function)
  %t11 = load {ptr, ptr}, ptr %source_s12151
  %t12 = call i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %t11)
  %t14 = icmp ne i8 %t12, 0
  %t15 = xor i1 %t14, 1
  %t13 = zext i1 %t15 to i8
  %t16 = icmp ne i8 %t13, 0
  br i1 %t16, label %L88, label %L89  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L88:
  ; [sparrow-templates.adb:69:10]
  ; ASSIGN .Error_At :=
  %t18 = getelementptr i8, ptr %this_s12150, i64 36  ; field
  %t19 = add i32 0, 1
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t19, ptr %t18  ; assignment
  ; [sparrow-templates.adb:70:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12152  ; assignment
  ; [sparrow-templates.adb:71:10]
  ; RETURN from Compile
  ret void
L89:
  br label %L87
  ; -- END IF
L87:
  ; [sparrow-templates.adb:74:7]
  ; ASSIGN .Source :=
  %t23 = getelementptr i8, ptr %this_s12150, i64 0  ; field
  %t26 = load {ptr, ptr}, ptr %source_s12151
  %a.bounds = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = trunc i64 %t37 to i32
  %t39 = icmp sgt i32 1, %t38
  br i1 %t39, label %L90, label %L91
L91:
  %t42 = icmp sge i32 1, 1
  %t43 = icmp sle i32 1, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L93, label %L92, !prof !1
L92:
  br label %L94
L94:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; bound check
  unreachable
L93:
  %t48 = icmp sge i32 %t38, 1
  %t49 = icmp sle i32 %t38, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L96, label %L95, !prof !1
L95:
  br label %L94  ; bound check
L96:
  br label %L90
L90:
  %t51 = sext i32 1 to i64
  %t52 = sext i32 %t38 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = add i64 %t56, 8  ; the bounds lead the elements
  %t58 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t57)  ; collection pool
  %t59 = getelementptr i8, ptr %t58, i64 8  ; past the bounds
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %t58, i32 0
  store i32 1, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %t58, i32 1
  store i32 %t38, ptr %a1.last.addr.61
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t58, 1
  store {ptr, ptr} %fat, ptr %t23  ; assignment
  ; [sparrow-templates.adb:75:7]
  %t65 = getelementptr i8, ptr %this_s12150, i64 0  ; field
  %t66 = load {ptr, ptr}, ptr %t65  ; .Source
  %a.data = extractvalue {ptr, ptr} %t66, 0
  %t68 = icmp eq ptr %a.data, null
  br i1 %t68, label %L97, label %L98, !prof !0
L97:
  br label %L94  ; access check (null dereference)
L98:
  %a.data.69 = extractvalue {ptr, ptr} %t66, 0
  %t70 = load {ptr, ptr}, ptr %source_s12151
  %a.bounds.71 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = sext i32 %a1.first.73 to i64
  %t77 = sext i32 %a1.last.75 to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %t82 = icmp slt i64 %t81, 0
  %t83 = select i1 %t82, i64 0, i64 %t81
  %a.bounds.84 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = sext i32 %a1.first.86 to i64
  %t90 = sext i32 %a1.last.88 to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = sext i32 %a1.first.96 to i64
  %t100 = sext i32 %a1.last.98 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = sext i32 %a1.first.106 to i64
  %t110 = sext i32 %a1.last.108 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t119 = sext i32 %a1.first.116 to i64
  %t120 = sext i32 %a1.last.118 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = icmp ne i64 %t104, 0
  %t126 = icmp ne i64 %t124, 0
  %t127 = or i1 %t125, %t126
  %t128 = icmp ne i64 %t94, %t114
  %t129 = and i1 %t128, %t127
  br i1 %t129, label %L99, label %L100, !prof !0
L99:
  br label %L94  ; length check failed
L100:
  %a.data.130 = extractvalue {ptr, ptr} %t70, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data.69, ptr %a.data.130, i64 %t83, i1 false)
  ; [sparrow-templates.adb:77:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t132 = getelementptr i8, ptr %this_s12150, i64 0  ; field
  %t133 = load {ptr, ptr}, ptr %t132  ; .Source
  %a.data.135 = extractvalue {ptr, ptr} %t133, 0
  %t136 = icmp eq ptr %a.data.135, null
  br i1 %t136, label %L101, label %L102, !prof !0
L101:
  br label %L94  ; access check (null dereference)
L102:
  store {ptr, ptr} %t133, ptr %t137
  store ptr %t137, ptr %s__renamed_addr_s12163
  ; [sparrow-templates.adb:80:10]
  ; ASSIGN Position :=
  %t138 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t138, ptr %position_s12156  ; assignment
  ; [sparrow-templates.adb:81:10]
  ; ASSIGN Literal_First :=
  %t140 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t140, ptr %literal_first_s12157  ; assignment
  ; [sparrow-templates.adb:82:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L103
  ; -- loop header (L103)
L103:
  ; -- WHILE condition
  %t143 = load i32, ptr %position_s12156
  %t145 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.146 = load {ptr, ptr}, ptr %t145
  %a.bounds.147 = extractvalue {ptr, ptr} %fat.146, 1
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = add i32 0, 1
  %t152 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.149, i32 %t150)
  %t153 = extractvalue {i32, i1} %t152, 0
  %t154 = extractvalue {i32, i1} %t152, 1
  br i1 %t154, label %L106, label %L107, !prof !0
L106:
  br label %L94  ; arithmetic overflow
L107:
  %t155 = icmp sle i32 %t143, %t153
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L104, label %L105  ; WHILE cond -> body/exit
  ; -- loop body (L104)
L104:
  ; [sparrow-templates.adb:83:13]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t158 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.159 = load {ptr, ptr}, ptr %t158
  %a.data.160 = extractvalue {ptr, ptr} %fat.159, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %fat.159, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t166 = load i32, ptr %position_s12156
  %t167 = load i32, ptr %position_s12156
  %t168 = add i32 0, 1
  %t170 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t167, i32 %t168)
  %t171 = extractvalue {i32, i1} %t170, 0
  %t172 = extractvalue {i32, i1} %t170, 1
  br i1 %t172, label %L109, label %L110, !prof !0
L109:
  br label %L94  ; arithmetic overflow
L110:
  %t173 = icmp slt i32 %t166, %a1.first.163
  %t174 = icmp sgt i32 %t166, %a1.last.165
  %t175 = or i1 %t173, %t174
  %t176 = icmp slt i32 %t171, %a1.first.163
  %t177 = or i1 %t175, %t176
  %t178 = icmp sgt i32 %t171, %a1.last.165
  %t179 = or i1 %t177, %t178
  %t180 = icmp sle i32 %t166, %t171
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L111, label %L112, !prof !0
L111:
  br label %L94  ; slice bound outside array
L112:
  %t182 = sub i32 %t166, %a1.first.163
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.160, i32 %t182  ; &A (slice'FIRST)
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t166, ptr %a1.first.addr.185
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t171, ptr %a1.last.addr.186
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr %a.bounds.slot, 1
  %t189 = getelementptr [2 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.190 = insertvalue {ptr, ptr} undef, ptr %t189, 0
  %fat.191 = insertvalue {ptr, ptr} %fat.data.190, ptr @.bnd1, 1
  %a.bounds.192 = extractvalue {ptr, ptr} %fat.188, 1
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.192, i32 0
  %a1.first.194 = load i32, ptr %a1.first.addr.193
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.192, i32 1
  %a1.last.196 = load i32, ptr %a1.last.addr.195
  %t197 = sext i32 %a1.first.194 to i64
  %t198 = sext i32 %a1.last.196 to i64
  %t199 = sub i64 %t198, %t197
  %t200 = add i64 %t199, 1
  %t201 = icmp sgt i64 %t197, %t198
  %t202 = select i1 %t201, i64 0, i64 %t200
  %a.bounds.203 = extractvalue {ptr, ptr} %fat.191, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %t208 = sext i32 %a1.first.205 to i64
  %t209 = sext i32 %a1.last.207 to i64
  %t210 = sub i64 %t209, %t208
  %t211 = add i64 %t210, 1
  %t212 = icmp sgt i64 %t208, %t209
  %t213 = select i1 %t212, i64 0, i64 %t211
  %t214 = icmp eq i64 %t202, %t213
  %a.data.215 = extractvalue {ptr, ptr} %fat.188, 0
  %a.data.216 = extractvalue {ptr, ptr} %fat.191, 0
  %t217 = icmp eq i64 %t202, 0
  %t218 = icmp eq i64 %t213, 0
  %t219 = and i1 %t217, %t218
  store i1 %t214, ptr %t220
  br i1 %t214, label %L113, label %L114
L113:
  %t221 = call i32 @memcmp (ptr %a.data.215, ptr %a.data.216, i64 %t202)
  %t222 = icmp eq i32 %t221, 0
  store i1 %t222, ptr %t220
  br label %L114
L114:
  %t223 = load i1, ptr %t220
  %t224 = or i1 %t219, %t223
  %t225 = xor i1 %t224, 1
  %t226 = zext i1 %t225 to i8
  %t227 = icmp ne i8 %t226, 0
  br i1 %t227, label %L115, label %L116  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L115:
  ; [sparrow-templates.adb:84:16]
  ; ASSIGN Position :=
  %t228 = load i32, ptr %position_s12156
  %t229 = add i32 0, 1
  %t231 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t228, i32 %t229)
  %t232 = extractvalue {i32, i1} %t231, 0
  %t233 = extractvalue {i32, i1} %t231, 1
  br i1 %t233, label %L117, label %L118, !prof !0
L117:
  br label %L94  ; arithmetic overflow
L118:
  %t237 = icmp sge i32 %t232, 1
  %t238 = icmp sle i32 %t232, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L120, label %L119, !prof !1
L119:
  br label %L94  ; bound check
L120:
  store i32 %t232, ptr %position_s12156  ; assignment
  br label %L108
L116:
  ; -- ELSE branch
  ; [sparrow-templates.adb:86:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:87:19]
  ; CONST Tag_First : i32
  %t240 = load i32, ptr %position_s12156
  store i32 %t240, ptr %tag_first_s12165
  ; [sparrow-templates.adb:88:19]
  ; CONST Triple : i8
  %t241 = load i32, ptr %position_s12156
  %t242 = add i32 0, 2
  %t244 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t241, i32 %t242)
  %t245 = extractvalue {i32, i1} %t244, 0
  %t246 = extractvalue {i32, i1} %t244, 1
  br i1 %t246, label %L121, label %L122, !prof !0
L121:
  br label %L94  ; arithmetic overflow
L122:
  %t248 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.249 = load {ptr, ptr}, ptr %t248
  %a.bounds.250 = extractvalue {ptr, ptr} %fat.249, 1
  %a1.last.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.252 = load i32, ptr %a1.last.addr.251
  %t253 = icmp sle i32 %t245, %a1.last.252
  %t254 = zext i1 %t253 to i8
  %t255 = icmp ne i8 %t254, 0
  br label %Landthen_check125
Landthen_check125:
  br i1 %t255, label %Landthen_right123, label %Landthen_done124
Landthen_right123:
  ; apply S (symbol)
  %t256 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.257 = load {ptr, ptr}, ptr %t256
  %a.data.258 = extractvalue {ptr, ptr} %fat.257, 0
  %a.bounds.259 = extractvalue {ptr, ptr} %fat.257, 1
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.259, i32 0
  %a1.first.261 = load i32, ptr %a1.first.addr.260
  %a1.last.addr.262 = getelementptr inbounds i32, ptr %a.bounds.259, i32 1
  %a1.last.263 = load i32, ptr %a1.last.addr.262
  %t264 = load i32, ptr %position_s12156
  %t265 = add i32 0, 2
  %t267 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t264, i32 %t265)
  %t268 = extractvalue {i32, i1} %t267, 0
  %t269 = extractvalue {i32, i1} %t267, 1
  br i1 %t269, label %L126, label %L127, !prof !0
L126:
  br label %L94  ; arithmetic overflow
L127:
  %a.last = sext i32 %t268 to i64
  %t271 = sext i32 %a1.first.261 to i64
  %t272 = sext i32 %a1.last.263 to i64
  %index.offset = sub i64 %a.last, %t271  ; index - first
  %t274 = sub i64 %t272, %t271
  %t275 = add i64 %t274, 1
  %t276 = icmp slt i64 %t275, 1
  %index.room = select i1 %t276, i64 0, i64 %t275  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L128, label %L129, !prof !0
L128:
  br label %L94  ; index check failed
L129:
  %t279 = sext i32 %t268 to i64
  %t280 = sext i32 %a1.first.261 to i64
  %elt.offset = sub nsw i64 %t279, %t280  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.258, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t284 = add i8 0, 123
  %t285 = icmp eq i8 %a.elt, %t284
  %t286 = zext i1 %t285 to i8
  %t287 = icmp ne i8 %t286, 0
  br label %Landthen_merge130
Landthen_merge130:
  br label %Landthen_done124
Landthen_done124:
  %t288 = phi i1 [ false, %Landthen_check125 ], [ %t287, %Landthen_merge130 ]
  %t289 = zext i1 %t288 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t289, ptr %triple_s12166
  ; [sparrow-templates.adb:89:19]
  ; CONST Closing : {ptr, ptr}
  ; [sparrow-templates.adb:89:48]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t290 = load i8, ptr %triple_s12166, !range !8
  %t291 = icmp ne i8 %t290, 0
  br i1 %t291, label %L132, label %L133  ; IF expression condition
L132:
  %t292 = getelementptr [3 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %t292, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr @.bnd2, 1
  br label %L134
L134:
  br label %L131
L133:
  %t295 = getelementptr [2 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.296 = insertvalue {ptr, ptr} undef, ptr %t295, 0
  %fat.297 = insertvalue {ptr, ptr} %fat.data.296, ptr @.bnd3, 1
  br label %L135
L135:
  br label %L131
L131:
  %t298 = phi {ptr, ptr} [ %fat.294, %L134 ], [ %fat.297, %L135 ]
  %a.data.299 = extractvalue {ptr, ptr} %t298, 0
  %a.bounds.300 = extractvalue {ptr, ptr} %t298, 1
  %a1.first.addr.301 = getelementptr inbounds i32, ptr %a.bounds.300, i32 0
  %a1.first.302 = load i32, ptr %a1.first.addr.301
  %a1.last.addr.303 = getelementptr inbounds i32, ptr %a.bounds.300, i32 1
  %a1.last.304 = load i32, ptr %a1.last.addr.303
  %t305 = sext i32 %a1.first.302 to i64
  %t306 = sext i32 %a1.last.304 to i64
  %t307 = sub i64 %t306, %t305
  %t308 = add i64 %t307, 1
  %t309 = icmp sgt i64 %t305, %t306
  %t310 = select i1 %t309, i64 0, i64 %t308
  %stack.now.311 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.312 = ptrtoint ptr %stack.now.311 to i64
  %frame.reaches = sub i64 %stack.now.addr.312, %t310  ; where this frame reaches
  %stack.floor.314 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.315 = icmp ugt i64 %frame.reaches, %stack.floor.314
  br i1 %stack.fits.315, label %L137, label %L136, !prof !1  ; stack extent probe
L136:
  call void @__ada_stack_check(i64 %t310)  ; storage exhaustion check
  br label %L137
L137:
  %t316 = alloca i8, i64 %t310, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t316)
  call void @llvm.memcpy.p0.p0.i64(ptr %t316, ptr %a.data.299, i64 %t310, i1 false)
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.slot.317, i32 0
  store i32 %a1.first.302, ptr %a1.first.addr.318
  %a1.last.addr.319 = getelementptr inbounds i32, ptr %a.bounds.slot.317, i32 1
  store i32 %a1.last.304, ptr %a1.last.addr.319
  %fat.data.320 = insertvalue {ptr, ptr} undef, ptr %t316, 0
  %fat.321 = insertvalue {ptr, ptr} %fat.data.320, ptr %a.bounds.slot.317, 1
  store {ptr, ptr} %fat.321, ptr %closing_s12167
  ; [sparrow-templates.adb:90:19]
  ; CONST Inner : i32
  %t322 = load i32, ptr %position_s12156
  ; [sparrow-templates.adb:90:64]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t323 = load i8, ptr %triple_s12166, !range !8
  %t324 = icmp ne i8 %t323, 0
  br i1 %t324, label %L139, label %L140  ; IF expression condition
L139:
  %t325 = add i32 0, 3
  br label %L141
L141:
  br label %L138
L140:
  %t326 = add i32 0, 2
  br label %L142
L142:
  br label %L138
L138:
  %t327 = phi i32 [ %t325, %L141 ], [ %t326, %L142 ]
  %t329 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t322, i32 %t327)
  %t330 = extractvalue {i32, i1} %t329, 0
  %t331 = extractvalue {i32, i1} %t329, 1
  br i1 %t331, label %L143, label %L144, !prof !0
L143:
  br label %L94  ; arithmetic overflow
L144:
  store i32 %t330, ptr %inner_s12168
  ; [sparrow-templates.adb:91:19]
  ; VAR Tag_Last : i32
  %t332 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t332, ptr %tag_last_s12169
  ; [sparrow-templates.adb:92:19]
  ; VAR Sigil : i8
  %t333 = add i8 0, 32
  ; bound check omitted: the operands confine the value to Char
  store i8 %t333, ptr %sigil_s12170
  ; [sparrow-templates.adb:93:19]
  ; VAR Kind : i8
  ; [sparrow-templates.adb:94:19]
  ; VAR Name_First : i32
  ; [sparrow-templates.adb:95:19]
  ; VAR Name_Last : i32
  ; [sparrow-templates.adb:96:19]
  ; VAR Standalone : i8
  ; [sparrow-templates.adb:97:19]
  ; VAR Line_First : i32
  ; [sparrow-templates.adb:98:19]
  ; VAR After : i32
  ; [sparrow-templates.adb:100:19]
  ; FOR Scan IN  ... LOOP
  ; -- storage for loop parameter Scan
  ; -- compute range bounds
  %t334 = load i32, ptr %inner_s12168
  %t336 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.337 = load {ptr, ptr}, ptr %t336
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.337, 1
  %a1.last.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.340 = load i32, ptr %a1.last.addr.339
  %t342 = load {ptr, ptr}, ptr %closing_s12167
  %a.bounds.343 = extractvalue {ptr, ptr} %t342, 1
  %a1.first.addr.344 = getelementptr inbounds i32, ptr %a.bounds.343, i32 0
  %a1.first.345 = load i32, ptr %a1.first.addr.344
  %a1.last.addr.346 = getelementptr inbounds i32, ptr %a.bounds.343, i32 1
  %a1.last.347 = load i32, ptr %a1.last.addr.346
  %t348 = sext i32 %a1.first.345 to i64
  %t349 = sext i32 %a1.last.347 to i64
  %t350 = sub i64 %t349, %t348
  %t351 = add i64 %t350, 1
  %t352 = icmp sgt i64 %t348, %t349
  %t353 = select i1 %t352, i64 0, i64 %t351
  %t355 = sext i32 %a1.last.340 to i64
  %t356 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t355, i64 %t353)
  %t357 = extractvalue {i64, i1} %t356, 0
  %t358 = extractvalue {i64, i1} %t356, 1
  br i1 %t358, label %L145, label %L146, !prof !0
L145:
  br label %L94  ; arithmetic overflow
L146:
  %t359 = add i32 0, 1
  %t361 = sext i32 %t359 to i64
  %t362 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t357, i64 %t361)
  %t363 = extractvalue {i64, i1} %t362, 0
  %t364 = extractvalue {i64, i1} %t362, 1
  br i1 %t364, label %L147, label %L148, !prof !0
L147:
  br label %L94  ; arithmetic overflow
L148:
  %t367 = sext i32 -2147483648 to i64
  %t368 = sext i32 2147483647 to i64
  %t369 = icmp sge i64 %t363, %t367
  %t370 = icmp sle i64 %t363, %t368
  %t371 = and i1 %t369, %t370
  br i1 %t371, label %L150, label %L149, !prof !1
L149:
  br label %L94  ; bound check
L150:
  %t372 = trunc i64 %t363 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Scan.range.null = icmp sgt i32 %t334, %t372
  br i1 %Scan.range.null, label %L154, label %L151, !prof !5  ; -> loop.exit / loop.init
L151:
  store i32 %t334, ptr %scan_s12177
  %iteration.mark.374 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L152
L152:
  %t375 = load i32, ptr %scan_s12177
  ; [sparrow-templates.adb:101:22]
  ; IF statement
  ; -- evaluate condition
  ; apply S (symbol)
  %t376 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.377 = load {ptr, ptr}, ptr %t376
  %a.data.378 = extractvalue {ptr, ptr} %fat.377, 0
  %a.bounds.379 = extractvalue {ptr, ptr} %fat.377, 1
  %a1.first.addr.380 = getelementptr inbounds i32, ptr %a.bounds.379, i32 0
  %a1.first.381 = load i32, ptr %a1.first.addr.380
  %a1.last.addr.382 = getelementptr inbounds i32, ptr %a.bounds.379, i32 1
  %a1.last.383 = load i32, ptr %a1.last.addr.382
  %t384 = load i32, ptr %scan_s12177
  %t385 = load i32, ptr %scan_s12177
  %t387 = load {ptr, ptr}, ptr %closing_s12167
  %a.bounds.388 = extractvalue {ptr, ptr} %t387, 1
  %a1.first.addr.389 = getelementptr inbounds i32, ptr %a.bounds.388, i32 0
  %a1.first.390 = load i32, ptr %a1.first.addr.389
  %a1.last.addr.391 = getelementptr inbounds i32, ptr %a.bounds.388, i32 1
  %a1.last.392 = load i32, ptr %a1.last.addr.391
  %t393 = sext i32 %a1.first.390 to i64
  %t394 = sext i32 %a1.last.392 to i64
  %t395 = sub i64 %t394, %t393
  %t396 = add i64 %t395, 1
  %t397 = icmp sgt i64 %t393, %t394
  %t398 = select i1 %t397, i64 0, i64 %t396
  %t400 = sext i32 %t385 to i64
  %t401 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t400, i64 %t398)
  %t402 = extractvalue {i64, i1} %t401, 0
  %t403 = extractvalue {i64, i1} %t401, 1
  br i1 %t403, label %L156, label %L157, !prof !0
L156:
  br label %L94  ; arithmetic overflow
L157:
  %t404 = add i32 0, 1
  %t406 = sext i32 %t404 to i64
  %t407 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t402, i64 %t406)
  %t408 = extractvalue {i64, i1} %t407, 0
  %t409 = extractvalue {i64, i1} %t407, 1
  br i1 %t409, label %L158, label %L159, !prof !0
L158:
  br label %L94  ; arithmetic overflow
L159:
  %t410 = trunc i64 %t408 to i32
  %t411 = icmp slt i32 %t384, %a1.first.381
  %t412 = icmp sgt i32 %t384, %a1.last.383
  %t413 = or i1 %t411, %t412
  %t414 = icmp slt i32 %t410, %a1.first.381
  %t415 = or i1 %t413, %t414
  %t416 = icmp sgt i32 %t410, %a1.last.383
  %t417 = or i1 %t415, %t416
  %t418 = icmp sle i32 %t384, %t410
  %t419 = and i1 %t417, %t418
  br i1 %t419, label %L160, label %L161, !prof !0
L160:
  br label %L94  ; slice bound outside array
L161:
  %t420 = sub i32 %t384, %a1.first.381
  %slice.data.421 = getelementptr inbounds [1 x i8], ptr %a.data.378, i32 %t420  ; &A (slice'FIRST)
  %a1.first.addr.423 = getelementptr inbounds i32, ptr %a.bounds.slot.422, i32 0
  store i32 %t384, ptr %a1.first.addr.423
  %a1.last.addr.424 = getelementptr inbounds i32, ptr %a.bounds.slot.422, i32 1
  store i32 %t410, ptr %a1.last.addr.424
  %fat.data.425 = insertvalue {ptr, ptr} undef, ptr %slice.data.421, 0
  %fat.426 = insertvalue {ptr, ptr} %fat.data.425, ptr %a.bounds.slot.422, 1
  %t427 = load {ptr, ptr}, ptr %closing_s12167
  %a.bounds.428 = extractvalue {ptr, ptr} %fat.426, 1
  %a1.first.addr.429 = getelementptr inbounds i32, ptr %a.bounds.428, i32 0
  %a1.first.430 = load i32, ptr %a1.first.addr.429
  %a1.last.addr.431 = getelementptr inbounds i32, ptr %a.bounds.428, i32 1
  %a1.last.432 = load i32, ptr %a1.last.addr.431
  %t433 = sext i32 %a1.first.430 to i64
  %t434 = sext i32 %a1.last.432 to i64
  %t435 = sub i64 %t434, %t433
  %t436 = add i64 %t435, 1
  %t437 = icmp sgt i64 %t433, %t434
  %t438 = select i1 %t437, i64 0, i64 %t436
  %a.bounds.439 = extractvalue {ptr, ptr} %t427, 1
  %a1.first.addr.440 = getelementptr inbounds i32, ptr %a.bounds.439, i32 0
  %a1.first.441 = load i32, ptr %a1.first.addr.440
  %a1.last.addr.442 = getelementptr inbounds i32, ptr %a.bounds.439, i32 1
  %a1.last.443 = load i32, ptr %a1.last.addr.442
  %t444 = sext i32 %a1.first.441 to i64
  %t445 = sext i32 %a1.last.443 to i64
  %t446 = sub i64 %t445, %t444
  %t447 = add i64 %t446, 1
  %t448 = icmp sgt i64 %t444, %t445
  %t449 = select i1 %t448, i64 0, i64 %t447
  %t450 = icmp eq i64 %t438, %t449
  %a.data.451 = extractvalue {ptr, ptr} %fat.426, 0
  %a.data.452 = extractvalue {ptr, ptr} %t427, 0
  %t453 = icmp eq i64 %t438, 0
  %t454 = icmp eq i64 %t449, 0
  %t455 = and i1 %t453, %t454
  store i1 %t450, ptr %t456
  br i1 %t450, label %L162, label %L163
L162:
  %t457 = call i32 @memcmp (ptr %a.data.451, ptr %a.data.452, i64 %t438)
  %t458 = icmp eq i32 %t457, 0
  store i1 %t458, ptr %t456
  br label %L163
L163:
  %t459 = load i1, ptr %t456
  %t460 = or i1 %t455, %t459
  %t461 = zext i1 %t460 to i8
  %t462 = icmp ne i8 %t461, 0
  br i1 %t462, label %L164, label %L165  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L164:
  ; [sparrow-templates.adb:102:25]
  ; ASSIGN Tag_Last :=
  %t463 = load i32, ptr %scan_s12177
  %t465 = load {ptr, ptr}, ptr %closing_s12167
  %a.bounds.466 = extractvalue {ptr, ptr} %t465, 1
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.466, i32 0
  %a1.first.468 = load i32, ptr %a1.first.addr.467
  %a1.last.addr.469 = getelementptr inbounds i32, ptr %a.bounds.466, i32 1
  %a1.last.470 = load i32, ptr %a1.last.addr.469
  %t471 = sext i32 %a1.first.468 to i64
  %t472 = sext i32 %a1.last.470 to i64
  %t473 = sub i64 %t472, %t471
  %t474 = add i64 %t473, 1
  %t475 = icmp sgt i64 %t471, %t472
  %t476 = select i1 %t475, i64 0, i64 %t474
  %t478 = sext i32 %t463 to i64
  %t479 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t478, i64 %t476)
  %t480 = extractvalue {i64, i1} %t479, 0
  %t481 = extractvalue {i64, i1} %t479, 1
  br i1 %t481, label %L166, label %L167, !prof !0
L166:
  br label %L94  ; arithmetic overflow
L167:
  %t482 = add i32 0, 1
  %t484 = sext i32 %t482 to i64
  %t485 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t480, i64 %t484)
  %t486 = extractvalue {i64, i1} %t485, 0
  %t487 = extractvalue {i64, i1} %t485, 1
  br i1 %t487, label %L168, label %L169, !prof !0
L168:
  br label %L94  ; arithmetic overflow
L169:
  %t491 = sext i32 0 to i64
  %t492 = sext i32 2147483647 to i64
  %t493 = icmp sge i64 %t486, %t491
  %t494 = icmp sle i64 %t486, %t492
  %t495 = and i1 %t493, %t494
  br i1 %t495, label %L171, label %L170, !prof !1
L170:
  br label %L94  ; bound check
L171:
  %t496 = trunc i64 %t486 to i32
  store i32 %t496, ptr %tag_last_s12169  ; assignment
  ; [sparrow-templates.adb:103:25]
  ; EXIT (innermost loop)
  br label %L154  ; unconditional exit
L165:
  br label %L155
  ; -- END IF
L155:
  br label %L153
L153:
  %Scan.at.last = icmp eq i32 %t375, %t372
  br i1 %Scan.at.last, label %L154, label %L172  ; -> loop.exit / loop.inc
L172:
  %t498 = add nsw i32 %t375, 1
  store i32 %t498, ptr %scan_s12177
  br label %L152
L154:
  ; [sparrow-templates.adb:106:19]
  ; IF statement
  ; -- evaluate condition
  %t499 = load i32, ptr %tag_last_s12169
  %t500 = add i32 0, 0
  %t501 = icmp eq i32 %t499, %t500
  %t502 = zext i1 %t501 to i8
  %t503 = icmp ne i8 %t502, 0
  br i1 %t503, label %L174, label %L175  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L174:
  ; [sparrow-templates.adb:107:22]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t504 = load i32, ptr %tag_first_s12165
  call void @refuse_s12158(ptr %__frame_base, i32 %t504)
  ; [sparrow-templates.adb:108:22]
  ; RETURN from Compile
  ret void
L175:
  br label %L173
  ; -- END IF
L173:
  ; [sparrow-templates.adb:111:19]
  ; ASSIGN Name_First :=
  %t505 = load i32, ptr %inner_s12168
  store i32 %t505, ptr %name_first_s12172  ; assignment
  ; [sparrow-templates.adb:112:19]
  ; ASSIGN Name_Last :=
  %t507 = load i32, ptr %tag_last_s12169
  %t509 = load {ptr, ptr}, ptr %closing_s12167
  %a.bounds.510 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.511 = getelementptr inbounds i32, ptr %a.bounds.510, i32 0
  %a1.first.512 = load i32, ptr %a1.first.addr.511
  %a1.last.addr.513 = getelementptr inbounds i32, ptr %a.bounds.510, i32 1
  %a1.last.514 = load i32, ptr %a1.last.addr.513
  %t515 = sext i32 %a1.first.512 to i64
  %t516 = sext i32 %a1.last.514 to i64
  %t517 = sub i64 %t516, %t515
  %t518 = add i64 %t517, 1
  %t519 = icmp sgt i64 %t515, %t516
  %t520 = select i1 %t519, i64 0, i64 %t518
  %t522 = sext i32 %t507 to i64
  %t523 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t522, i64 %t520)
  %t524 = extractvalue {i64, i1} %t523, 0
  %t525 = extractvalue {i64, i1} %t523, 1
  br i1 %t525, label %L176, label %L177, !prof !0
L176:
  br label %L94  ; arithmetic overflow
L177:
  %t529 = sext i32 0 to i64
  %t530 = sext i32 2147483647 to i64
  %t531 = icmp sge i64 %t524, %t529
  %t532 = icmp sle i64 %t524, %t530
  %t533 = and i1 %t531, %t532
  br i1 %t533, label %L179, label %L178, !prof !1
L178:
  br label %L94  ; bound check
L179:
  %t534 = trunc i64 %t524 to i32
  store i32 %t534, ptr %name_last_s12173  ; assignment
  ; [sparrow-templates.adb:113:19]
  ; IF statement
  ; -- evaluate condition
  %t535 = load i8, ptr %triple_s12166, !range !8
  %t537 = icmp ne i8 %t535, 0
  %t538 = xor i1 %t537, 1
  %t536 = zext i1 %t538 to i8
  %t539 = icmp ne i8 %t536, 0
  br label %Landthen_check183
Landthen_check183:
  br i1 %t539, label %Landthen_right181, label %Landthen_done182
Landthen_right181:
  %t540 = load i32, ptr %name_first_s12172
  %t541 = load i32, ptr %name_last_s12173
  %t542 = icmp sle i32 %t540, %t541
  %t543 = zext i1 %t542 to i8
  %t544 = icmp ne i8 %t543, 0
  br label %Landthen_merge184
Landthen_merge184:
  br label %Landthen_done182
Landthen_done182:
  %t545 = phi i1 [ false, %Landthen_check183 ], [ %t544, %Landthen_merge184 ]
  %t546 = zext i1 %t545 to i8
  %t547 = icmp ne i8 %t546, 0
  br label %Landthen_check187
Landthen_check187:
  br i1 %t547, label %Landthen_right185, label %Landthen_done186
Landthen_right185:
  ; apply S (symbol)
  %t548 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.549 = load {ptr, ptr}, ptr %t548
  %a.data.550 = extractvalue {ptr, ptr} %fat.549, 0
  %a.bounds.551 = extractvalue {ptr, ptr} %fat.549, 1
  %a1.first.addr.552 = getelementptr inbounds i32, ptr %a.bounds.551, i32 0
  %a1.first.553 = load i32, ptr %a1.first.addr.552
  %a1.last.addr.554 = getelementptr inbounds i32, ptr %a.bounds.551, i32 1
  %a1.last.555 = load i32, ptr %a1.last.addr.554
  %t556 = load i32, ptr %name_first_s12172
  %a.last.557 = sext i32 %t556 to i64
  %t558 = sext i32 %a1.first.553 to i64
  %t559 = sext i32 %a1.last.555 to i64
  %index.offset.560 = sub i64 %a.last.557, %t558  ; index - first
  %t561 = sub i64 %t559, %t558
  %t562 = add i64 %t561, 1
  %t563 = icmp slt i64 %t562, 1
  %index.room.564 = select i1 %t563, i64 0, i64 %t562  ; the elements
  %index.outside.565 = icmp uge i64 %index.offset.560, %index.room.564
  br i1 %index.outside.565, label %L188, label %L189, !prof !0
L188:
  br label %L94  ; index check failed
L189:
  %t566 = sext i32 %t556 to i64
  %t567 = sext i32 %a1.first.553 to i64
  %elt.offset.568 = sub nsw i64 %t566, %t567  ; index - A'FIRST
  %a.elt.addr.569 = getelementptr inbounds i8, ptr %a.data.550, i64 %elt.offset.568  ; &A (I)
  %a.elt.570 = load i8, ptr %a.elt.addr.569  ; A (I)
  store i1 true, ptr %t571
  %t572 = add i8 0, 35
  %t573 = icmp eq i8 %a.elt.570, %t572
  %t574 = xor i1 %t573, 1
  %t575 = load i1, ptr %t571
  %t576 = and i1 %t575, %t574
  store i1 %t576, ptr %t571
  %t577 = load i1, ptr %t571
  br i1 %t577, label %L191, label %L190  ; try the next choice while none has matched
L191:
  %t578 = add i8 0, 94
  %t579 = icmp eq i8 %a.elt.570, %t578
  %t580 = xor i1 %t579, 1
  %t581 = load i1, ptr %t571
  %t582 = and i1 %t581, %t580
  store i1 %t582, ptr %t571
  %t583 = load i1, ptr %t571
  br i1 %t583, label %L192, label %L190  ; try the next choice while none has matched
L192:
  %t584 = add i8 0, 47
  %t585 = icmp eq i8 %a.elt.570, %t584
  %t586 = xor i1 %t585, 1
  %t587 = load i1, ptr %t571
  %t588 = and i1 %t587, %t586
  store i1 %t588, ptr %t571
  %t589 = load i1, ptr %t571
  br i1 %t589, label %L193, label %L190  ; try the next choice while none has matched
L193:
  %t590 = add i8 0, 33
  %t591 = icmp eq i8 %a.elt.570, %t590
  %t592 = xor i1 %t591, 1
  %t593 = load i1, ptr %t571
  %t594 = and i1 %t593, %t592
  store i1 %t594, ptr %t571
  %t595 = load i1, ptr %t571
  br i1 %t595, label %L194, label %L190  ; try the next choice while none has matched
L194:
  %t596 = add i8 0, 62
  %t597 = icmp eq i8 %a.elt.570, %t596
  %t598 = xor i1 %t597, 1
  %t599 = load i1, ptr %t571
  %t600 = and i1 %t599, %t598
  store i1 %t600, ptr %t571
  %t601 = load i1, ptr %t571
  br i1 %t601, label %L195, label %L190  ; try the next choice while none has matched
L195:
  %t602 = add i8 0, 38
  %t603 = icmp eq i8 %a.elt.570, %t602
  %t604 = xor i1 %t603, 1
  %t605 = load i1, ptr %t571
  %t606 = and i1 %t605, %t604
  store i1 %t606, ptr %t571
  %t607 = load i1, ptr %t571
  br i1 %t607, label %L196, label %L190  ; try the next choice while none has matched
L196:
  %t608 = add i8 0, 61
  %t609 = icmp eq i8 %a.elt.570, %t608
  %t610 = xor i1 %t609, 1
  %t611 = load i1, ptr %t571
  %t612 = and i1 %t611, %t610
  store i1 %t612, ptr %t571
  br label %L190
L190:
  %t613 = load i1, ptr %t571
  %t614 = xor i1 %t613, 1
  %t615 = zext i1 %t614 to i8
  %t616 = icmp ne i8 %t615, 0
  br label %Landthen_merge197
Landthen_merge197:
  br label %Landthen_done186
Landthen_done186:
  %t617 = phi i1 [ false, %Landthen_check187 ], [ %t616, %Landthen_merge197 ]
  %t618 = zext i1 %t617 to i8
  %t619 = icmp ne i8 %t618, 0
  br i1 %t619, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-templates.adb:116:22]
  ; ASSIGN Sigil :=
  ; apply S (symbol)
  %t620 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.621 = load {ptr, ptr}, ptr %t620
  %a.data.622 = extractvalue {ptr, ptr} %fat.621, 0
  %a.bounds.623 = extractvalue {ptr, ptr} %fat.621, 1
  %a1.first.addr.624 = getelementptr inbounds i32, ptr %a.bounds.623, i32 0
  %a1.first.625 = load i32, ptr %a1.first.addr.624
  %a1.last.addr.626 = getelementptr inbounds i32, ptr %a.bounds.623, i32 1
  %a1.last.627 = load i32, ptr %a1.last.addr.626
  %t628 = load i32, ptr %name_first_s12172
  %a.last.629 = sext i32 %t628 to i64
  %t630 = sext i32 %a1.first.625 to i64
  %t631 = sext i32 %a1.last.627 to i64
  %index.offset.632 = sub i64 %a.last.629, %t630  ; index - first
  %t633 = sub i64 %t631, %t630
  %t634 = add i64 %t633, 1
  %t635 = icmp slt i64 %t634, 1
  %index.room.636 = select i1 %t635, i64 0, i64 %t634  ; the elements
  %index.outside.637 = icmp uge i64 %index.offset.632, %index.room.636
  br i1 %index.outside.637, label %L200, label %L201, !prof !0
L200:
  br label %L94  ; index check failed
L201:
  %t638 = sext i32 %t628 to i64
  %t639 = sext i32 %a1.first.625 to i64
  %elt.offset.640 = sub nsw i64 %t638, %t639  ; index - A'FIRST
  %a.elt.addr.641 = getelementptr inbounds i8, ptr %a.data.622, i64 %elt.offset.640  ; &A (I)
  %a.elt.642 = load i8, ptr %a.elt.addr.641  ; A (I)
  %t646 = zext i8 %a.elt.642 to i32
  %t647 = icmp sge i32 %t646, 0
  %t648 = icmp sle i32 %t646, 255
  %t649 = and i1 %t647, %t648
  br i1 %t649, label %L203, label %L202, !prof !1
L202:
  br label %L94  ; bound check
L203:
  store i8 %a.elt.642, ptr %sigil_s12170  ; assignment
  ; [sparrow-templates.adb:117:22]
  ; ASSIGN Name_First :=
  %t650 = load i32, ptr %name_first_s12172
  %t651 = add i32 0, 1
  %t653 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t650, i32 %t651)
  %t654 = extractvalue {i32, i1} %t653, 0
  %t655 = extractvalue {i32, i1} %t653, 1
  br i1 %t655, label %L204, label %L205, !prof !0
L204:
  br label %L94  ; arithmetic overflow
L205:
  %t659 = icmp sge i32 %t654, 1
  %t660 = icmp sle i32 %t654, 2147483647
  %t661 = and i1 %t659, %t660
  br i1 %t661, label %L207, label %L206, !prof !1
L206:
  br label %L94  ; bound check
L207:
  store i32 %t654, ptr %name_first_s12172  ; assignment
  br label %L180
L199:
  br label %L180
  ; -- END IF
L180:
  ; [sparrow-templates.adb:119:19]
  ; IF statement
  ; -- evaluate condition
  %t662 = load i8, ptr %sigil_s12170
  %t663 = add i8 0, 61
  %t664 = icmp eq i8 %t662, %t663
  %t665 = zext i1 %t664 to i8
  %t666 = icmp ne i8 %t665, 0
  br i1 %t666, label %L209, label %L210  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L209:
  ; [sparrow-templates.adb:120:22]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t667 = load i32, ptr %tag_first_s12165
  call void @refuse_s12158(ptr %__frame_base, i32 %t667)
  ; [sparrow-templates.adb:121:22]
  ; RETURN from Compile
  ret void
L210:
  br label %L208
  ; -- END IF
L208:
  ; [sparrow-templates.adb:123:19]
  ; LOOP (anonymous)
  %iteration.mark.668 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L211
  ; -- loop header (L211)
L211:
  ; -- WHILE condition
  %t669 = load i32, ptr %name_first_s12172
  %t670 = load i32, ptr %name_last_s12173
  %t671 = icmp sle i32 %t669, %t670
  %t672 = zext i1 %t671 to i8
  %t673 = icmp ne i8 %t672, 0
  br label %Landthen_check216
Landthen_check216:
  br i1 %t673, label %Landthen_right214, label %Landthen_done215
Landthen_right214:
  ; apply Is_Blank (function)
  ; apply S (symbol)
  %t674 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.675 = load {ptr, ptr}, ptr %t674
  %a.data.676 = extractvalue {ptr, ptr} %fat.675, 0
  %a.bounds.677 = extractvalue {ptr, ptr} %fat.675, 1
  %a1.first.addr.678 = getelementptr inbounds i32, ptr %a.bounds.677, i32 0
  %a1.first.679 = load i32, ptr %a1.first.addr.678
  %a1.last.addr.680 = getelementptr inbounds i32, ptr %a.bounds.677, i32 1
  %a1.last.681 = load i32, ptr %a1.last.addr.680
  %t682 = load i32, ptr %name_first_s12172
  %a.last.683 = sext i32 %t682 to i64
  %t684 = sext i32 %a1.first.679 to i64
  %t685 = sext i32 %a1.last.681 to i64
  %index.offset.686 = sub i64 %a.last.683, %t684  ; index - first
  %t687 = sub i64 %t685, %t684
  %t688 = add i64 %t687, 1
  %t689 = icmp slt i64 %t688, 1
  %index.room.690 = select i1 %t689, i64 0, i64 %t688  ; the elements
  %index.outside.691 = icmp uge i64 %index.offset.686, %index.room.690
  br i1 %index.outside.691, label %L217, label %L218, !prof !0
L217:
  br label %L94  ; index check failed
L218:
  %t692 = sext i32 %t682 to i64
  %t693 = sext i32 %a1.first.679 to i64
  %elt.offset.694 = sub nsw i64 %t692, %t693  ; index - A'FIRST
  %a.elt.addr.695 = getelementptr inbounds i8, ptr %a.data.676, i64 %elt.offset.694  ; &A (I)
  %a.elt.696 = load i8, ptr %a.elt.addr.695  ; A (I)
  %t699 = zext i8 %a.elt.696 to i32
  %t700 = icmp sge i32 %t699, 0
  %t701 = icmp sle i32 %t699, 255
  %t702 = and i1 %t700, %t701
  br i1 %t702, label %L220, label %L219, !prof !1
L219:
  br label %L94  ; bound check
L220:
  %t703 = call i8 @sparrow__templates__is_blank_s3819386617(i8 %a.elt.696)
  %t704 = icmp ne i8 %t703, 0
  br label %Landthen_merge221
Landthen_merge221:
  br label %Landthen_done215
Landthen_done215:
  %t705 = phi i1 [ false, %Landthen_check216 ], [ %t704, %Landthen_merge221 ]
  %t706 = zext i1 %t705 to i8
  %t707 = icmp ne i8 %t706, 0
  br i1 %t707, label %L212, label %L213  ; WHILE cond -> body/exit
  ; -- loop body (L212)
L212:
  ; [sparrow-templates.adb:124:22]
  ; ASSIGN Name_First :=
  %t708 = load i32, ptr %name_first_s12172
  %t709 = add i32 0, 1
  %t711 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t708, i32 %t709)
  %t712 = extractvalue {i32, i1} %t711, 0
  %t713 = extractvalue {i32, i1} %t711, 1
  br i1 %t713, label %L222, label %L223, !prof !0
L222:
  br label %L94  ; arithmetic overflow
L223:
  %t717 = icmp sge i32 %t712, 1
  %t718 = icmp sle i32 %t712, 2147483647
  %t719 = and i1 %t717, %t718
  br i1 %t719, label %L225, label %L224, !prof !1
L224:
  br label %L94  ; bound check
L225:
  store i32 %t712, ptr %name_first_s12172  ; assignment
  ; -- back to loop header
  br label %L211
  ; -- END LOOP (L213)
L213:
  ; [sparrow-templates.adb:126:19]
  ; LOOP (anonymous)
  %iteration.mark.720 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L226
  ; -- loop header (L226)
L226:
  ; -- WHILE condition
  %t721 = load i32, ptr %name_last_s12173
  %t722 = load i32, ptr %name_first_s12172
  %t723 = icmp sge i32 %t721, %t722
  %t724 = zext i1 %t723 to i8
  %t725 = icmp ne i8 %t724, 0
  br label %Landthen_check231
Landthen_check231:
  br i1 %t725, label %Landthen_right229, label %Landthen_done230
Landthen_right229:
  ; apply Is_Blank (function)
  ; apply S (symbol)
  %t726 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.727 = load {ptr, ptr}, ptr %t726
  %a.data.728 = extractvalue {ptr, ptr} %fat.727, 0
  %a.bounds.729 = extractvalue {ptr, ptr} %fat.727, 1
  %a1.first.addr.730 = getelementptr inbounds i32, ptr %a.bounds.729, i32 0
  %a1.first.731 = load i32, ptr %a1.first.addr.730
  %a1.last.addr.732 = getelementptr inbounds i32, ptr %a.bounds.729, i32 1
  %a1.last.733 = load i32, ptr %a1.last.addr.732
  %t734 = load i32, ptr %name_last_s12173
  %a.last.735 = sext i32 %t734 to i64
  %t736 = sext i32 %a1.first.731 to i64
  %t737 = sext i32 %a1.last.733 to i64
  %index.offset.738 = sub i64 %a.last.735, %t736  ; index - first
  %t739 = sub i64 %t737, %t736
  %t740 = add i64 %t739, 1
  %t741 = icmp slt i64 %t740, 1
  %index.room.742 = select i1 %t741, i64 0, i64 %t740  ; the elements
  %index.outside.743 = icmp uge i64 %index.offset.738, %index.room.742
  br i1 %index.outside.743, label %L232, label %L233, !prof !0
L232:
  br label %L94  ; index check failed
L233:
  %t744 = sext i32 %t734 to i64
  %t745 = sext i32 %a1.first.731 to i64
  %elt.offset.746 = sub nsw i64 %t744, %t745  ; index - A'FIRST
  %a.elt.addr.747 = getelementptr inbounds i8, ptr %a.data.728, i64 %elt.offset.746  ; &A (I)
  %a.elt.748 = load i8, ptr %a.elt.addr.747  ; A (I)
  %t751 = zext i8 %a.elt.748 to i32
  %t752 = icmp sge i32 %t751, 0
  %t753 = icmp sle i32 %t751, 255
  %t754 = and i1 %t752, %t753
  br i1 %t754, label %L235, label %L234, !prof !1
L234:
  br label %L94  ; bound check
L235:
  %t755 = call i8 @sparrow__templates__is_blank_s3819386617(i8 %a.elt.748)
  %t756 = icmp ne i8 %t755, 0
  br label %Landthen_merge236
Landthen_merge236:
  br label %Landthen_done230
Landthen_done230:
  %t757 = phi i1 [ false, %Landthen_check231 ], [ %t756, %Landthen_merge236 ]
  %t758 = zext i1 %t757 to i8
  %t759 = icmp ne i8 %t758, 0
  br i1 %t759, label %L227, label %L228  ; WHILE cond -> body/exit
  ; -- loop body (L227)
L227:
  ; [sparrow-templates.adb:127:22]
  ; ASSIGN Name_Last :=
  %t760 = load i32, ptr %name_last_s12173
  %t761 = add i32 0, 1
  %t763 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t760, i32 %t761)
  %t764 = extractvalue {i32, i1} %t763, 0
  %t765 = extractvalue {i32, i1} %t763, 1
  br i1 %t765, label %L237, label %L238, !prof !0
L237:
  br label %L94  ; arithmetic overflow
L238:
  %t769 = icmp sge i32 %t764, 0
  %t770 = icmp sle i32 %t764, 2147483647
  %t771 = and i1 %t769, %t770
  br i1 %t771, label %L240, label %L239, !prof !1
L239:
  br label %L94  ; bound check
L240:
  store i32 %t764, ptr %name_last_s12173  ; assignment
  ; -- back to loop header
  br label %L226
  ; -- END LOOP (L228)
L228:
  ; [sparrow-templates.adb:129:19]
  ; IF statement
  ; -- evaluate condition
  %t772 = load i8, ptr %sigil_s12170
  %t773 = add i8 0, 33
  %t774 = icmp ne i8 %t772, %t773
  %t775 = zext i1 %t774 to i8
  %t776 = icmp ne i8 %t775, 0
  br label %Landthen_check244
Landthen_check244:
  br i1 %t776, label %Landthen_right242, label %Landthen_done243
Landthen_right242:
  %t777 = load i32, ptr %name_last_s12173
  %t778 = load i32, ptr %name_first_s12172
  %t779 = icmp slt i32 %t777, %t778
  %t780 = zext i1 %t779 to i8
  %t781 = icmp ne i8 %t780, 0
  br label %Landthen_merge245
Landthen_merge245:
  br label %Landthen_done243
Landthen_done243:
  %t782 = phi i1 [ false, %Landthen_check244 ], [ %t781, %Landthen_merge245 ]
  %t783 = zext i1 %t782 to i8
  %t784 = icmp ne i8 %t783, 0
  br i1 %t784, label %L246, label %L247  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L246:
  ; [sparrow-templates.adb:130:22]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t785 = load i32, ptr %tag_first_s12165
  call void @refuse_s12158(ptr %__frame_base, i32 %t785)
  ; [sparrow-templates.adb:131:22]
  ; RETURN from Compile
  ret void
L247:
  br label %L241
  ; -- END IF
L241:
  ; [sparrow-templates.adb:134:19]
  ; ASSIGN Kind :=
  ; [sparrow-templates.adb:134:28]
  ; CASE expression
  ; -- evaluate selecting expression
  %t786 = load i8, ptr %sigil_s12170
  ; -- dispatch 7 alternative(s): 6 switch entry(s), 0 range compare(s)
  switch i8 %t786, label %L255 [ i8 35, label %L249 i8 94, label %L250 i8 47, label %L251 i8 62, label %L252 i8 38, label %L253 i8 33, label %L254 ]
  ; -- CASE expression alternatives
L249:
  br label %L256
L256:
  br label %L248
L250:
  br label %L257
L257:
  br label %L248
L251:
  br label %L258
L258:
  br label %L248
L252:
  br label %L259
L259:
  br label %L248
L253:
  br label %L260
L260:
  br label %L248
L254:
  br label %L261
L261:
  br label %L248
L255:
  ; [sparrow-templates.adb:141:50]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t793 = load i8, ptr %triple_s12166, !range !8
  %t794 = icmp ne i8 %t793, 0
  br i1 %t794, label %L263, label %L264  ; IF expression condition
L263:
  br label %L265
L265:
  br label %L262
L264:
  br label %L266
L266:
  br label %L262
L262:
  %t797 = phi i8 [ 2, %L265 ], [ 1, %L266 ]
  br label %L267
L267:
  br label %L248
L248:
  %t798 = phi i8 [ 3, %L256 ], [ 4, %L257 ], [ 5, %L258 ], [ 6, %L259 ], [ 2, %L260 ], [ 0, %L261 ], [ %t797, %L267 ]
  store i8 %t798, ptr %kind_s12171  ; assignment
  ; [sparrow-templates.adb:144:19]
  ; ASSIGN Line_First :=
  %t800 = load i32, ptr %tag_first_s12165
  store i32 %t800, ptr %line_first_s12175  ; assignment
  ; [sparrow-templates.adb:145:19]
  ; LOOP (anonymous)
  %iteration.mark.802 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L268
  ; -- loop header (L268)
L268:
  ; -- WHILE condition
  %t803 = load i32, ptr %line_first_s12175
  %t804 = load i32, ptr %literal_first_s12157
  %t805 = icmp sgt i32 %t803, %t804
  %t806 = zext i1 %t805 to i8
  %t807 = icmp ne i8 %t806, 0
  br label %Landthen_check273
Landthen_check273:
  br i1 %t807, label %Landthen_right271, label %Landthen_done272
Landthen_right271:
  ; apply Is_Blank (function)
  ; apply S (symbol)
  %t808 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.809 = load {ptr, ptr}, ptr %t808
  %a.data.810 = extractvalue {ptr, ptr} %fat.809, 0
  %a.bounds.811 = extractvalue {ptr, ptr} %fat.809, 1
  %a1.first.addr.812 = getelementptr inbounds i32, ptr %a.bounds.811, i32 0
  %a1.first.813 = load i32, ptr %a1.first.addr.812
  %a1.last.addr.814 = getelementptr inbounds i32, ptr %a.bounds.811, i32 1
  %a1.last.815 = load i32, ptr %a1.last.addr.814
  %t816 = load i32, ptr %line_first_s12175
  %t817 = add i32 0, 1
  %t819 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t816, i32 %t817)
  %t820 = extractvalue {i32, i1} %t819, 0
  %t821 = extractvalue {i32, i1} %t819, 1
  br i1 %t821, label %L274, label %L275, !prof !0
L274:
  br label %L94  ; arithmetic overflow
L275:
  %a.last.822 = sext i32 %t820 to i64
  %t823 = sext i32 %a1.first.813 to i64
  %t824 = sext i32 %a1.last.815 to i64
  %index.offset.825 = sub i64 %a.last.822, %t823  ; index - first
  %t826 = sub i64 %t824, %t823
  %t827 = add i64 %t826, 1
  %t828 = icmp slt i64 %t827, 1
  %index.room.829 = select i1 %t828, i64 0, i64 %t827  ; the elements
  %index.outside.830 = icmp uge i64 %index.offset.825, %index.room.829
  br i1 %index.outside.830, label %L276, label %L277, !prof !0
L276:
  br label %L94  ; index check failed
L277:
  %t831 = sext i32 %t820 to i64
  %t832 = sext i32 %a1.first.813 to i64
  %elt.offset.833 = sub nsw i64 %t831, %t832  ; index - A'FIRST
  %a.elt.addr.834 = getelementptr inbounds i8, ptr %a.data.810, i64 %elt.offset.833  ; &A (I)
  %a.elt.835 = load i8, ptr %a.elt.addr.834  ; A (I)
  %t838 = zext i8 %a.elt.835 to i32
  %t839 = icmp sge i32 %t838, 0
  %t840 = icmp sle i32 %t838, 255
  %t841 = and i1 %t839, %t840
  br i1 %t841, label %L279, label %L278, !prof !1
L278:
  br label %L94  ; bound check
L279:
  %t842 = call i8 @sparrow__templates__is_blank_s3819386617(i8 %a.elt.835)
  %t843 = icmp ne i8 %t842, 0
  br label %Landthen_merge280
Landthen_merge280:
  br label %Landthen_done272
Landthen_done272:
  %t844 = phi i1 [ false, %Landthen_check273 ], [ %t843, %Landthen_merge280 ]
  %t845 = zext i1 %t844 to i8
  %t846 = icmp ne i8 %t845, 0
  br i1 %t846, label %L269, label %L270  ; WHILE cond -> body/exit
  ; -- loop body (L269)
L269:
  ; [sparrow-templates.adb:146:22]
  ; ASSIGN Line_First :=
  %t847 = load i32, ptr %line_first_s12175
  %t848 = add i32 0, 1
  %t850 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t847, i32 %t848)
  %t851 = extractvalue {i32, i1} %t850, 0
  %t852 = extractvalue {i32, i1} %t850, 1
  br i1 %t852, label %L281, label %L282, !prof !0
L281:
  br label %L94  ; arithmetic overflow
L282:
  %t856 = icmp sge i32 %t851, 1
  %t857 = icmp sle i32 %t851, 2147483647
  %t858 = and i1 %t856, %t857
  br i1 %t858, label %L284, label %L283, !prof !1
L283:
  br label %L94  ; bound check
L284:
  store i32 %t851, ptr %line_first_s12175  ; assignment
  ; -- back to loop header
  br label %L268
  ; -- END LOOP (L270)
L270:
  ; [sparrow-templates.adb:148:19]
  ; ASSIGN After :=
  %t859 = load i32, ptr %tag_last_s12169
  %t860 = add i32 0, 1
  %t862 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t859, i32 %t860)
  %t863 = extractvalue {i32, i1} %t862, 0
  %t864 = extractvalue {i32, i1} %t862, 1
  br i1 %t864, label %L285, label %L286, !prof !0
L285:
  br label %L94  ; arithmetic overflow
L286:
  %t868 = icmp sge i32 %t863, 1
  %t869 = icmp sle i32 %t863, 2147483647
  %t870 = and i1 %t868, %t869
  br i1 %t870, label %L288, label %L287, !prof !1
L287:
  br label %L94  ; bound check
L288:
  store i32 %t863, ptr %after_s12176  ; assignment
  ; [sparrow-templates.adb:149:19]
  ; LOOP (anonymous)
  %iteration.mark.871 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L289
  ; -- loop header (L289)
L289:
  ; -- WHILE condition
  %t872 = load i32, ptr %after_s12176
  %t874 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.875 = load {ptr, ptr}, ptr %t874
  %a.bounds.876 = extractvalue {ptr, ptr} %fat.875, 1
  %a1.last.addr.877 = getelementptr inbounds i32, ptr %a.bounds.876, i32 1
  %a1.last.878 = load i32, ptr %a1.last.addr.877
  %t879 = icmp sle i32 %t872, %a1.last.878
  %t880 = zext i1 %t879 to i8
  %t881 = icmp ne i8 %t880, 0
  br label %Landthen_check294
Landthen_check294:
  br i1 %t881, label %Landthen_right292, label %Landthen_done293
Landthen_right292:
  ; apply Is_Blank (function)
  ; apply S (symbol)
  %t882 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.883 = load {ptr, ptr}, ptr %t882
  %a.data.884 = extractvalue {ptr, ptr} %fat.883, 0
  %a.bounds.885 = extractvalue {ptr, ptr} %fat.883, 1
  %a1.first.addr.886 = getelementptr inbounds i32, ptr %a.bounds.885, i32 0
  %a1.first.887 = load i32, ptr %a1.first.addr.886
  %a1.last.addr.888 = getelementptr inbounds i32, ptr %a.bounds.885, i32 1
  %a1.last.889 = load i32, ptr %a1.last.addr.888
  %t890 = load i32, ptr %after_s12176
  %a.last.891 = sext i32 %t890 to i64
  %t892 = sext i32 %a1.first.887 to i64
  %t893 = sext i32 %a1.last.889 to i64
  %index.offset.894 = sub i64 %a.last.891, %t892  ; index - first
  %t895 = sub i64 %t893, %t892
  %t896 = add i64 %t895, 1
  %t897 = icmp slt i64 %t896, 1
  %index.room.898 = select i1 %t897, i64 0, i64 %t896  ; the elements
  %index.outside.899 = icmp uge i64 %index.offset.894, %index.room.898
  br i1 %index.outside.899, label %L295, label %L296, !prof !0
L295:
  br label %L94  ; index check failed
L296:
  %t900 = sext i32 %t890 to i64
  %t901 = sext i32 %a1.first.887 to i64
  %elt.offset.902 = sub nsw i64 %t900, %t901  ; index - A'FIRST
  %a.elt.addr.903 = getelementptr inbounds i8, ptr %a.data.884, i64 %elt.offset.902  ; &A (I)
  %a.elt.904 = load i8, ptr %a.elt.addr.903  ; A (I)
  %t907 = zext i8 %a.elt.904 to i32
  %t908 = icmp sge i32 %t907, 0
  %t909 = icmp sle i32 %t907, 255
  %t910 = and i1 %t908, %t909
  br i1 %t910, label %L298, label %L297, !prof !1
L297:
  br label %L94  ; bound check
L298:
  %t911 = call i8 @sparrow__templates__is_blank_s3819386617(i8 %a.elt.904)
  %t912 = icmp ne i8 %t911, 0
  br label %Landthen_merge299
Landthen_merge299:
  br label %Landthen_done293
Landthen_done293:
  %t913 = phi i1 [ false, %Landthen_check294 ], [ %t912, %Landthen_merge299 ]
  %t914 = zext i1 %t913 to i8
  %t915 = icmp ne i8 %t914, 0
  br i1 %t915, label %L290, label %L291  ; WHILE cond -> body/exit
  ; -- loop body (L290)
L290:
  ; [sparrow-templates.adb:150:22]
  ; ASSIGN After :=
  %t916 = load i32, ptr %after_s12176
  %t917 = add i32 0, 1
  %t919 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t916, i32 %t917)
  %t920 = extractvalue {i32, i1} %t919, 0
  %t921 = extractvalue {i32, i1} %t919, 1
  br i1 %t921, label %L300, label %L301, !prof !0
L300:
  br label %L94  ; arithmetic overflow
L301:
  %t925 = icmp sge i32 %t920, 1
  %t926 = icmp sle i32 %t920, 2147483647
  %t927 = and i1 %t925, %t926
  br i1 %t927, label %L303, label %L302, !prof !1
L302:
  br label %L94  ; bound check
L303:
  store i32 %t920, ptr %after_s12176  ; assignment
  ; -- back to loop header
  br label %L289
  ; -- END LOOP (L291)
L291:
  ; [sparrow-templates.adb:152:19]
  ; ASSIGN Standalone :=
  %t928 = load i8, ptr %sigil_s12170
  store i1 true, ptr %t929
  %t930 = add i8 0, 35
  %t931 = icmp eq i8 %t928, %t930
  %t932 = xor i1 %t931, 1
  %t933 = load i1, ptr %t929
  %t934 = and i1 %t933, %t932
  store i1 %t934, ptr %t929
  %t935 = load i1, ptr %t929
  br i1 %t935, label %L305, label %L304  ; try the next choice while none has matched
L305:
  %t936 = add i8 0, 94
  %t937 = icmp eq i8 %t928, %t936
  %t938 = xor i1 %t937, 1
  %t939 = load i1, ptr %t929
  %t940 = and i1 %t939, %t938
  store i1 %t940, ptr %t929
  %t941 = load i1, ptr %t929
  br i1 %t941, label %L306, label %L304  ; try the next choice while none has matched
L306:
  %t942 = add i8 0, 47
  %t943 = icmp eq i8 %t928, %t942
  %t944 = xor i1 %t943, 1
  %t945 = load i1, ptr %t929
  %t946 = and i1 %t945, %t944
  store i1 %t946, ptr %t929
  %t947 = load i1, ptr %t929
  br i1 %t947, label %L307, label %L304  ; try the next choice while none has matched
L307:
  %t948 = add i8 0, 33
  %t949 = icmp eq i8 %t928, %t948
  %t950 = xor i1 %t949, 1
  %t951 = load i1, ptr %t929
  %t952 = and i1 %t951, %t950
  store i1 %t952, ptr %t929
  %t953 = load i1, ptr %t929
  br i1 %t953, label %L308, label %L304  ; try the next choice while none has matched
L308:
  %t954 = add i8 0, 62
  %t955 = icmp eq i8 %t928, %t954
  %t956 = xor i1 %t955, 1
  %t957 = load i1, ptr %t929
  %t958 = and i1 %t957, %t956
  store i1 %t958, ptr %t929
  br label %L304
L304:
  %t959 = load i1, ptr %t929
  %t960 = xor i1 %t959, 1
  %t961 = zext i1 %t960 to i8
  %t962 = icmp ne i8 %t961, 0
  br label %Landthen_check311
Landthen_check311:
  br i1 %t962, label %Landthen_right309, label %Landthen_done310
Landthen_right309:
  %t963 = load i32, ptr %line_first_s12175
  %t964 = add i32 0, 1
  %t965 = icmp eq i32 %t963, %t964
  %t966 = zext i1 %t965 to i8
  %t967 = icmp ne i8 %t966, 0
  br label %Lorelse_check314
Lorelse_check314:
  br i1 %t967, label %Lorelse_done313, label %Lorelse_right312
Lorelse_right312:
  ; apply S (symbol)
  %t968 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.969 = load {ptr, ptr}, ptr %t968
  %a.data.970 = extractvalue {ptr, ptr} %fat.969, 0
  %a.bounds.971 = extractvalue {ptr, ptr} %fat.969, 1
  %a1.first.addr.972 = getelementptr inbounds i32, ptr %a.bounds.971, i32 0
  %a1.first.973 = load i32, ptr %a1.first.addr.972
  %a1.last.addr.974 = getelementptr inbounds i32, ptr %a.bounds.971, i32 1
  %a1.last.975 = load i32, ptr %a1.last.addr.974
  %t976 = load i32, ptr %line_first_s12175
  %t977 = add i32 0, 1
  %t979 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t976, i32 %t977)
  %t980 = extractvalue {i32, i1} %t979, 0
  %t981 = extractvalue {i32, i1} %t979, 1
  br i1 %t981, label %L315, label %L316, !prof !0
L315:
  br label %L94  ; arithmetic overflow
L316:
  %a.last.982 = sext i32 %t980 to i64
  %t983 = sext i32 %a1.first.973 to i64
  %t984 = sext i32 %a1.last.975 to i64
  %index.offset.985 = sub i64 %a.last.982, %t983  ; index - first
  %t986 = sub i64 %t984, %t983
  %t987 = add i64 %t986, 1
  %t988 = icmp slt i64 %t987, 1
  %index.room.989 = select i1 %t988, i64 0, i64 %t987  ; the elements
  %index.outside.990 = icmp uge i64 %index.offset.985, %index.room.989
  br i1 %index.outside.990, label %L317, label %L318, !prof !0
L317:
  br label %L94  ; index check failed
L318:
  %t991 = sext i32 %t980 to i64
  %t992 = sext i32 %a1.first.973 to i64
  %elt.offset.993 = sub nsw i64 %t991, %t992  ; index - A'FIRST
  %a.elt.addr.994 = getelementptr inbounds i8, ptr %a.data.970, i64 %elt.offset.993  ; &A (I)
  %a.elt.995 = load i8, ptr %a.elt.addr.994  ; A (I)
  %t997 = icmp eq i8 %a.elt.995, 10
  %t998 = zext i1 %t997 to i8
  %t999 = icmp ne i8 %t998, 0
  br label %Lorelse_merge319
Lorelse_merge319:
  br label %Lorelse_done313
Lorelse_done313:
  %t1000 = phi i1 [ true, %Lorelse_check314 ], [ %t999, %Lorelse_merge319 ]
  %t1001 = zext i1 %t1000 to i8
  %t1002 = icmp ne i8 %t1001, 0
  br label %Landthen_merge320
Landthen_merge320:
  br label %Landthen_done310
Landthen_done310:
  %t1003 = phi i1 [ false, %Landthen_check311 ], [ %t1002, %Landthen_merge320 ]
  %t1004 = zext i1 %t1003 to i8
  %t1005 = icmp ne i8 %t1004, 0
  br label %Landthen_check323
Landthen_check323:
  br i1 %t1005, label %Landthen_right321, label %Landthen_done322
Landthen_right321:
  %t1006 = load i32, ptr %after_s12176
  %t1008 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1009 = load {ptr, ptr}, ptr %t1008
  %a.bounds.1010 = extractvalue {ptr, ptr} %fat.1009, 1
  %a1.last.addr.1011 = getelementptr inbounds i32, ptr %a.bounds.1010, i32 1
  %a1.last.1012 = load i32, ptr %a1.last.addr.1011
  %t1013 = icmp sgt i32 %t1006, %a1.last.1012
  %t1014 = zext i1 %t1013 to i8
  %t1015 = icmp ne i8 %t1014, 0
  br label %Lorelse_check326
Lorelse_check326:
  br i1 %t1015, label %Lorelse_done325, label %Lorelse_right324
Lorelse_right324:
  ; apply S (symbol)
  %t1016 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1017 = load {ptr, ptr}, ptr %t1016
  %a.data.1018 = extractvalue {ptr, ptr} %fat.1017, 0
  %a.bounds.1019 = extractvalue {ptr, ptr} %fat.1017, 1
  %a1.first.addr.1020 = getelementptr inbounds i32, ptr %a.bounds.1019, i32 0
  %a1.first.1021 = load i32, ptr %a1.first.addr.1020
  %a1.last.addr.1022 = getelementptr inbounds i32, ptr %a.bounds.1019, i32 1
  %a1.last.1023 = load i32, ptr %a1.last.addr.1022
  %t1024 = load i32, ptr %after_s12176
  %a.last.1025 = sext i32 %t1024 to i64
  %t1026 = sext i32 %a1.first.1021 to i64
  %t1027 = sext i32 %a1.last.1023 to i64
  %index.offset.1028 = sub i64 %a.last.1025, %t1026  ; index - first
  %t1029 = sub i64 %t1027, %t1026
  %t1030 = add i64 %t1029, 1
  %t1031 = icmp slt i64 %t1030, 1
  %index.room.1032 = select i1 %t1031, i64 0, i64 %t1030  ; the elements
  %index.outside.1033 = icmp uge i64 %index.offset.1028, %index.room.1032
  br i1 %index.outside.1033, label %L327, label %L328, !prof !0
L327:
  br label %L94  ; index check failed
L328:
  %t1034 = sext i32 %t1024 to i64
  %t1035 = sext i32 %a1.first.1021 to i64
  %elt.offset.1036 = sub nsw i64 %t1034, %t1035  ; index - A'FIRST
  %a.elt.addr.1037 = getelementptr inbounds i8, ptr %a.data.1018, i64 %elt.offset.1036  ; &A (I)
  %a.elt.1038 = load i8, ptr %a.elt.addr.1037  ; A (I)
  %t1040 = icmp eq i8 %a.elt.1038, 10
  %t1041 = zext i1 %t1040 to i8
  %t1042 = icmp ne i8 %t1041, 0
  br label %Lorelse_merge329
Lorelse_merge329:
  br label %Lorelse_done325
Lorelse_done325:
  %t1043 = phi i1 [ true, %Lorelse_check326 ], [ %t1042, %Lorelse_merge329 ]
  %t1044 = zext i1 %t1043 to i8
  %t1045 = icmp ne i8 %t1044, 0
  br label %Lorelse_check332
Lorelse_check332:
  br i1 %t1045, label %Lorelse_done331, label %Lorelse_right330
Lorelse_right330:
  ; apply S (symbol)
  %t1046 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1047 = load {ptr, ptr}, ptr %t1046
  %a.data.1048 = extractvalue {ptr, ptr} %fat.1047, 0
  %a.bounds.1049 = extractvalue {ptr, ptr} %fat.1047, 1
  %a1.first.addr.1050 = getelementptr inbounds i32, ptr %a.bounds.1049, i32 0
  %a1.first.1051 = load i32, ptr %a1.first.addr.1050
  %a1.last.addr.1052 = getelementptr inbounds i32, ptr %a.bounds.1049, i32 1
  %a1.last.1053 = load i32, ptr %a1.last.addr.1052
  %t1054 = load i32, ptr %after_s12176
  %a.last.1055 = sext i32 %t1054 to i64
  %t1056 = sext i32 %a1.first.1051 to i64
  %t1057 = sext i32 %a1.last.1053 to i64
  %index.offset.1058 = sub i64 %a.last.1055, %t1056  ; index - first
  %t1059 = sub i64 %t1057, %t1056
  %t1060 = add i64 %t1059, 1
  %t1061 = icmp slt i64 %t1060, 1
  %index.room.1062 = select i1 %t1061, i64 0, i64 %t1060  ; the elements
  %index.outside.1063 = icmp uge i64 %index.offset.1058, %index.room.1062
  br i1 %index.outside.1063, label %L333, label %L334, !prof !0
L333:
  br label %L94  ; index check failed
L334:
  %t1064 = sext i32 %t1054 to i64
  %t1065 = sext i32 %a1.first.1051 to i64
  %elt.offset.1066 = sub nsw i64 %t1064, %t1065  ; index - A'FIRST
  %a.elt.addr.1067 = getelementptr inbounds i8, ptr %a.data.1048, i64 %elt.offset.1066  ; &A (I)
  %a.elt.1068 = load i8, ptr %a.elt.addr.1067  ; A (I)
  %t1070 = icmp eq i8 %a.elt.1068, 13
  %t1071 = zext i1 %t1070 to i8
  %t1072 = icmp ne i8 %t1071, 0
  br label %Landthen_check337
Landthen_check337:
  br i1 %t1072, label %Landthen_right335, label %Landthen_done336
Landthen_right335:
  %t1073 = load i32, ptr %after_s12176
  %t1075 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1076 = load {ptr, ptr}, ptr %t1075
  %a.bounds.1077 = extractvalue {ptr, ptr} %fat.1076, 1
  %a1.last.addr.1078 = getelementptr inbounds i32, ptr %a.bounds.1077, i32 1
  %a1.last.1079 = load i32, ptr %a1.last.addr.1078
  %t1080 = icmp slt i32 %t1073, %a1.last.1079
  %t1081 = zext i1 %t1080 to i8
  %t1082 = icmp ne i8 %t1081, 0
  br label %Landthen_merge338
Landthen_merge338:
  br label %Landthen_done336
Landthen_done336:
  %t1083 = phi i1 [ false, %Landthen_check337 ], [ %t1082, %Landthen_merge338 ]
  %t1084 = zext i1 %t1083 to i8
  %t1085 = icmp ne i8 %t1084, 0
  br label %Landthen_check341
Landthen_check341:
  br i1 %t1085, label %Landthen_right339, label %Landthen_done340
Landthen_right339:
  ; apply S (symbol)
  %t1086 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1087 = load {ptr, ptr}, ptr %t1086
  %a.data.1088 = extractvalue {ptr, ptr} %fat.1087, 0
  %a.bounds.1089 = extractvalue {ptr, ptr} %fat.1087, 1
  %a1.first.addr.1090 = getelementptr inbounds i32, ptr %a.bounds.1089, i32 0
  %a1.first.1091 = load i32, ptr %a1.first.addr.1090
  %a1.last.addr.1092 = getelementptr inbounds i32, ptr %a.bounds.1089, i32 1
  %a1.last.1093 = load i32, ptr %a1.last.addr.1092
  %t1094 = load i32, ptr %after_s12176
  %t1095 = add i32 0, 1
  %t1097 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1094, i32 %t1095)
  %t1098 = extractvalue {i32, i1} %t1097, 0
  %t1099 = extractvalue {i32, i1} %t1097, 1
  br i1 %t1099, label %L342, label %L343, !prof !0
L342:
  br label %L94  ; arithmetic overflow
L343:
  %a.last.1100 = sext i32 %t1098 to i64
  %t1101 = sext i32 %a1.first.1091 to i64
  %t1102 = sext i32 %a1.last.1093 to i64
  %index.offset.1103 = sub i64 %a.last.1100, %t1101  ; index - first
  %t1104 = sub i64 %t1102, %t1101
  %t1105 = add i64 %t1104, 1
  %t1106 = icmp slt i64 %t1105, 1
  %index.room.1107 = select i1 %t1106, i64 0, i64 %t1105  ; the elements
  %index.outside.1108 = icmp uge i64 %index.offset.1103, %index.room.1107
  br i1 %index.outside.1108, label %L344, label %L345, !prof !0
L344:
  br label %L94  ; index check failed
L345:
  %t1109 = sext i32 %t1098 to i64
  %t1110 = sext i32 %a1.first.1091 to i64
  %elt.offset.1111 = sub nsw i64 %t1109, %t1110  ; index - A'FIRST
  %a.elt.addr.1112 = getelementptr inbounds i8, ptr %a.data.1088, i64 %elt.offset.1111  ; &A (I)
  %a.elt.1113 = load i8, ptr %a.elt.addr.1112  ; A (I)
  %t1115 = icmp eq i8 %a.elt.1113, 10
  %t1116 = zext i1 %t1115 to i8
  %t1117 = icmp ne i8 %t1116, 0
  br label %Landthen_merge346
Landthen_merge346:
  br label %Landthen_done340
Landthen_done340:
  %t1118 = phi i1 [ false, %Landthen_check341 ], [ %t1117, %Landthen_merge346 ]
  %t1119 = zext i1 %t1118 to i8
  %t1120 = icmp ne i8 %t1119, 0
  br label %Lorelse_merge347
Lorelse_merge347:
  br label %Lorelse_done331
Lorelse_done331:
  %t1121 = phi i1 [ true, %Lorelse_check332 ], [ %t1120, %Lorelse_merge347 ]
  %t1122 = zext i1 %t1121 to i8
  %t1123 = icmp ne i8 %t1122, 0
  br label %Landthen_merge348
Landthen_merge348:
  br label %Landthen_done322
Landthen_done322:
  %t1124 = phi i1 [ false, %Landthen_check323 ], [ %t1123, %Landthen_merge348 ]
  %t1125 = zext i1 %t1124 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t1125, ptr %standalone_s12174  ; assignment
  ; [sparrow-templates.adb:157:19]
  ; IF statement
  ; -- evaluate condition
  %t1127 = load i8, ptr %standalone_s12174, !range !8
  %t1128 = icmp ne i8 %t1127, 0
  br i1 %t1128, label %L350, label %L351  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L350:
  ; [sparrow-templates.adb:158:22]
  ; ASSIGN After :=
  ; [sparrow-templates.adb:158:32]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t1129 = load i32, ptr %after_s12176
  %t1131 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1132 = load {ptr, ptr}, ptr %t1131
  %a.bounds.1133 = extractvalue {ptr, ptr} %fat.1132, 1
  %a1.last.addr.1134 = getelementptr inbounds i32, ptr %a.bounds.1133, i32 1
  %a1.last.1135 = load i32, ptr %a1.last.addr.1134
  %t1136 = icmp sgt i32 %t1129, %a1.last.1135
  %t1137 = zext i1 %t1136 to i8
  %t1138 = icmp ne i8 %t1137, 0
  br i1 %t1138, label %L353, label %L354  ; IF expression condition
L353:
  %t1139 = load i32, ptr %after_s12176
  br label %L355
L355:
  br label %L352
L354:
  ; -- condition of arm #2
  ; apply S (symbol)
  %t1140 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1141 = load {ptr, ptr}, ptr %t1140
  %a.data.1142 = extractvalue {ptr, ptr} %fat.1141, 0
  %a.bounds.1143 = extractvalue {ptr, ptr} %fat.1141, 1
  %a1.first.addr.1144 = getelementptr inbounds i32, ptr %a.bounds.1143, i32 0
  %a1.first.1145 = load i32, ptr %a1.first.addr.1144
  %a1.last.addr.1146 = getelementptr inbounds i32, ptr %a.bounds.1143, i32 1
  %a1.last.1147 = load i32, ptr %a1.last.addr.1146
  %t1148 = load i32, ptr %after_s12176
  %a.last.1149 = sext i32 %t1148 to i64
  %t1150 = sext i32 %a1.first.1145 to i64
  %t1151 = sext i32 %a1.last.1147 to i64
  %index.offset.1152 = sub i64 %a.last.1149, %t1150  ; index - first
  %t1153 = sub i64 %t1151, %t1150
  %t1154 = add i64 %t1153, 1
  %t1155 = icmp slt i64 %t1154, 1
  %index.room.1156 = select i1 %t1155, i64 0, i64 %t1154  ; the elements
  %index.outside.1157 = icmp uge i64 %index.offset.1152, %index.room.1156
  br i1 %index.outside.1157, label %L356, label %L357, !prof !0
L356:
  br label %L94  ; index check failed
L357:
  %t1158 = sext i32 %t1148 to i64
  %t1159 = sext i32 %a1.first.1145 to i64
  %elt.offset.1160 = sub nsw i64 %t1158, %t1159  ; index - A'FIRST
  %a.elt.addr.1161 = getelementptr inbounds i8, ptr %a.data.1142, i64 %elt.offset.1160  ; &A (I)
  %a.elt.1162 = load i8, ptr %a.elt.addr.1161  ; A (I)
  %t1164 = icmp eq i8 %a.elt.1162, 13
  %t1165 = zext i1 %t1164 to i8
  %t1166 = icmp ne i8 %t1165, 0
  br i1 %t1166, label %L358, label %L359  ; IF expression condition
L358:
  %t1167 = load i32, ptr %after_s12176
  %t1168 = add i32 0, 2
  %t1170 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1167, i32 %t1168)
  %t1171 = extractvalue {i32, i1} %t1170, 0
  %t1172 = extractvalue {i32, i1} %t1170, 1
  br i1 %t1172, label %L360, label %L361, !prof !0
L360:
  br label %L94  ; arithmetic overflow
L361:
  br label %L362
L362:
  br label %L352
L359:
  %t1173 = load i32, ptr %after_s12176
  %t1174 = add i32 0, 1
  %t1176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1173, i32 %t1174)
  %t1177 = extractvalue {i32, i1} %t1176, 0
  %t1178 = extractvalue {i32, i1} %t1176, 1
  br i1 %t1178, label %L363, label %L364, !prof !0
L363:
  br label %L94  ; arithmetic overflow
L364:
  br label %L365
L365:
  br label %L352
L352:
  %t1179 = phi i32 [ %t1139, %L355 ], [ %t1171, %L362 ], [ %t1177, %L365 ]
  store i32 %t1179, ptr %after_s12176  ; assignment
  ; [sparrow-templates.adb:159:22]
  ; CALL Add_Literal
  ; apply Add_Literal (procedure)
  %t1181 = load i32, ptr %literal_first_s12157
  %t1182 = load i32, ptr %line_first_s12175
  %t1183 = add i32 0, 1
  %t1185 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1182, i32 %t1183)
  %t1186 = extractvalue {i32, i1} %t1185, 0
  %t1187 = extractvalue {i32, i1} %t1185, 1
  br i1 %t1187, label %L366, label %L367, !prof !0
L366:
  br label %L94  ; arithmetic overflow
L367:
  call void @add_literal_s12160(ptr %__frame_base, i32 %t1181, i32 %t1186)
  br label %L349
L351:
  ; -- ELSE branch
  ; [sparrow-templates.adb:161:22]
  ; ASSIGN After :=
  %t1188 = load i32, ptr %tag_last_s12169
  %t1189 = add i32 0, 1
  %t1191 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1188, i32 %t1189)
  %t1192 = extractvalue {i32, i1} %t1191, 0
  %t1193 = extractvalue {i32, i1} %t1191, 1
  br i1 %t1193, label %L368, label %L369, !prof !0
L368:
  br label %L94  ; arithmetic overflow
L369:
  %t1197 = icmp sge i32 %t1192, 1
  %t1198 = icmp sle i32 %t1192, 2147483647
  %t1199 = and i1 %t1197, %t1198
  br i1 %t1199, label %L371, label %L370, !prof !1
L370:
  br label %L94  ; bound check
L371:
  store i32 %t1192, ptr %after_s12176  ; assignment
  ; [sparrow-templates.adb:162:22]
  ; CALL Add_Literal
  ; apply Add_Literal (procedure)
  %t1200 = load i32, ptr %literal_first_s12157
  %t1201 = load i32, ptr %tag_first_s12165
  %t1202 = add i32 0, 1
  %t1204 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1201, i32 %t1202)
  %t1205 = extractvalue {i32, i1} %t1204, 0
  %t1206 = extractvalue {i32, i1} %t1204, 1
  br i1 %t1206, label %L372, label %L373, !prof !0
L372:
  br label %L94  ; arithmetic overflow
L373:
  call void @add_literal_s12160(ptr %__frame_base, i32 %t1200, i32 %t1205)
  br label %L349
  ; -- END IF
L349:
  ; [sparrow-templates.adb:165:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t1207 = load i8, ptr %kind_s12171
  ; -- dispatch 4 alternative(s): 4 switch entry(s), 0 range compare(s)
  switch i8 %t1207, label %L378 [ i8 0, label %L375 i8 3, label %L376 i8 4, label %L376 i8 5, label %L377 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L375)
L375:
  br label %L374
  ; -- alternative #2 body (L376)
L376:
  ; [sparrow-templates.adb:169:25]
  ; IF statement
  ; -- evaluate condition
  %t1208 = load i32, ptr %open_total_s12155
  %t1209 = add i32 0, 100  ; Last'LAST(1)
  %t1210 = icmp eq i32 %t1208, %t1209
  %t1211 = zext i1 %t1210 to i8
  %t1212 = icmp ne i8 %t1211, 0
  br i1 %t1212, label %L380, label %L381  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L380:
  ; [sparrow-templates.adb:170:28]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t1213 = load i32, ptr %tag_first_s12165
  call void @refuse_s12158(ptr %__frame_base, i32 %t1213)
  ; [sparrow-templates.adb:171:28]
  ; RETURN from Compile
  ret void
L381:
  br label %L379
  ; -- END IF
L379:
  ; [sparrow-templates.adb:173:25]
  ; CALL Add_Operation
  ; apply Add_Operation (procedure)
  %t1216 = getelementptr i8, ptr %t1215, i64 0  ; field
  %t1217 = load i8, ptr %kind_s12171
  store i8 %t1217, ptr %t1216
  %t1218 = getelementptr i8, ptr %t1215, i64 1  ; field
  %t1219 = load i32, ptr %name_first_s12172
  store i32 %t1219, ptr %t1218
  %t1220 = getelementptr i8, ptr %t1215, i64 5  ; field
  %t1221 = load i32, ptr %name_last_s12173
  store i32 %t1221, ptr %t1220
  %t1222 = getelementptr i8, ptr %t1215, i64 9  ; field
  %t1223 = add i32 0, 0
  %t1226 = icmp sge i32 %t1223, 0
  %t1227 = icmp sle i32 %t1223, 2147483647
  %t1228 = and i1 %t1226, %t1227
  br i1 %t1228, label %L383, label %L382, !prof !1
L382:
  br label %L94  ; bound check
L383:
  store i32 %t1223, ptr %t1222
  call void @sparrow__templates__add_operation_s3050956520(ptr %this_s12150, ptr %t1215)
  ; [sparrow-templates.adb:174:25]
  ; ASSIGN Open_Total :=
  %t1229 = load i32, ptr %open_total_s12155
  %t1230 = add i32 0, 1
  %t1232 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1229, i32 %t1230)
  %t1233 = extractvalue {i32, i1} %t1232, 0
  %t1234 = extractvalue {i32, i1} %t1232, 1
  br i1 %t1234, label %L384, label %L385, !prof !0
L384:
  br label %L94  ; arithmetic overflow
L385:
  %t1238 = icmp sge i32 %t1233, 0
  %t1239 = icmp sle i32 %t1233, 2147483647
  %t1240 = and i1 %t1238, %t1239
  br i1 %t1240, label %L387, label %L386, !prof !1
L386:
  br label %L94  ; bound check
L387:
  store i32 %t1233, ptr %open_total_s12155  ; assignment
  ; [sparrow-templates.adb:175:25]
  ; ASSIGN indexed/slice :=
  %t1242 = load i32, ptr %open_total_s12155
  %index.below.first = icmp slt i32 %t1242, 1
  %index.above.last = icmp sgt i32 %t1242, 100
  %t1245 = or i1 %index.below.first, %index.above.last
  br i1 %t1245, label %L388, label %L389, !prof !0
L388:
  br label %L94  ; index check failed
L389:
  %t1246 = zext i32 %t1242 to i64
  %elt.offset.1247 = sub nsw i64 %t1246, 1  ; index - A'FIRST
  %a.elt.addr.1248 = getelementptr inbounds i32, ptr %open_sections_s12153, i64 %elt.offset.1247  ; &A (I)
  %t1250 = getelementptr i8, ptr %this_s12150, i64 32  ; field
  %t1251 = load i32, ptr %t1250  ; .Operation_Total
  %t1254 = icmp sge i32 %t1251, 1
  %t1255 = icmp sle i32 %t1251, 2147483647
  %t1256 = and i1 %t1254, %t1255
  br i1 %t1256, label %L391, label %L390, !prof !1
L390:
  br label %L94  ; bound check
L391:
  store i32 %t1251, ptr %a.elt.addr.1248  ; assignment
  ; [sparrow-templates.adb:176:25]
  ; ASSIGN indexed/slice :=
  %t1258 = load i32, ptr %open_total_s12155
  %index.below.first.1259 = icmp slt i32 %t1258, 1
  %index.above.last.1260 = icmp sgt i32 %t1258, 100
  %t1261 = or i1 %index.below.first.1259, %index.above.last.1260
  br i1 %t1261, label %L392, label %L393, !prof !0
L392:
  br label %L94  ; index check failed
L393:
  %t1262 = zext i32 %t1258 to i64
  %elt.offset.1263 = sub nsw i64 %t1262, 1  ; index - A'FIRST
  %a.elt.addr.1264 = getelementptr inbounds i32, ptr %open_tags_s12154, i64 %elt.offset.1263  ; &A (I)
  %t1265 = load i32, ptr %tag_first_s12165
  store i32 %t1265, ptr %a.elt.addr.1264  ; assignment
  br label %L374
  ; -- alternative #3 body (L377)
L377:
  ; [sparrow-templates.adb:178:25]
  ; IF statement
  ; -- evaluate condition
  %t1266 = load i32, ptr %open_total_s12155
  %t1267 = add i32 0, 0
  %t1268 = icmp eq i32 %t1266, %t1267
  %t1269 = zext i1 %t1268 to i8
  %t1270 = icmp ne i8 %t1269, 0
  br label %Lorelse_check397
Lorelse_check397:
  br i1 %t1270, label %Lorelse_done396, label %Lorelse_right395
Lorelse_right395:
  ; apply S (symbol)
  %t1271 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1272 = load {ptr, ptr}, ptr %t1271
  %a.data.1273 = extractvalue {ptr, ptr} %fat.1272, 0
  %a.bounds.1274 = extractvalue {ptr, ptr} %fat.1272, 1
  %a1.first.addr.1275 = getelementptr inbounds i32, ptr %a.bounds.1274, i32 0
  %a1.first.1276 = load i32, ptr %a1.first.addr.1275
  %a1.last.addr.1277 = getelementptr inbounds i32, ptr %a.bounds.1274, i32 1
  %a1.last.1278 = load i32, ptr %a1.last.addr.1277
  %t1280 = getelementptr i8, ptr %this_s12150, i64 16  ; field
  %t1281 = load {ptr, ptr}, ptr %t1280  ; .Operations
  %a.data.1282 = extractvalue {ptr, ptr} %t1281, 0
  %a.bounds.1283 = extractvalue {ptr, ptr} %t1281, 1
  %a1.first.addr.1284 = getelementptr inbounds i32, ptr %a.bounds.1283, i32 0
  %a1.first.1285 = load i32, ptr %a1.first.addr.1284
  %a1.last.addr.1286 = getelementptr inbounds i32, ptr %a.bounds.1283, i32 1
  %a1.last.1287 = load i32, ptr %a1.last.addr.1286
  %t1288 = icmp eq ptr %a.data.1282, null
  br i1 %t1288, label %L398, label %L399, !prof !0
L398:
  br label %L94  ; access check (null dereference)
L399:
  ; apply Open_Sections (symbol)
  %t1290 = load i32, ptr %open_total_s12155
  %index.below.first.1291 = icmp slt i32 %t1290, 1
  %index.above.last.1292 = icmp sgt i32 %t1290, 100
  %t1293 = or i1 %index.below.first.1291, %index.above.last.1292
  br i1 %t1293, label %L400, label %L401, !prof !0
L400:
  br label %L94  ; index check failed
L401:
  %t1294 = zext i32 %t1290 to i64
  %elt.offset.1295 = sub nsw i64 %t1294, 1  ; index - A'FIRST
  %a.elt.addr.1296 = getelementptr inbounds i32, ptr %open_sections_s12153, i64 %elt.offset.1295  ; &A (I)
  %a.elt.1297 = load i32, ptr %a.elt.addr.1296  ; A (I)
  %a.last.1298 = sext i32 %a.elt.1297 to i64
  %t1299 = sext i32 %a1.first.1285 to i64
  %t1300 = sext i32 %a1.last.1287 to i64
  %index.offset.1301 = sub i64 %a.last.1298, %t1299  ; index - first
  %t1302 = sub i64 %t1300, %t1299
  %t1303 = add i64 %t1302, 1
  %t1304 = icmp slt i64 %t1303, 1
  %index.room.1305 = select i1 %t1304, i64 0, i64 %t1303  ; the elements
  %index.outside.1306 = icmp uge i64 %index.offset.1301, %index.room.1305
  br i1 %index.outside.1306, label %L402, label %L403, !prof !0
L402:
  br label %L94  ; index check failed
L403:
  %t1307 = sext i32 %a.elt.1297 to i64
  %t1308 = sext i32 %a1.first.1285 to i64
  %elt.offset.1309 = sub nsw i64 %t1307, %t1308  ; index - A'FIRST
  %a.elt.addr.1310 = getelementptr inbounds [13 x i8], ptr %a.data.1282, i64 %elt.offset.1309  ; &A (I) (composite component)
  %t1311 = getelementptr i8, ptr %a.elt.addr.1310, i64 1  ; field
  %t1312 = load i32, ptr %t1311  ; .First
  %t1314 = getelementptr i8, ptr %this_s12150, i64 16  ; field
  %t1315 = load {ptr, ptr}, ptr %t1314  ; .Operations
  %a.data.1316 = extractvalue {ptr, ptr} %t1315, 0
  %a.bounds.1317 = extractvalue {ptr, ptr} %t1315, 1
  %a1.first.addr.1318 = getelementptr inbounds i32, ptr %a.bounds.1317, i32 0
  %a1.first.1319 = load i32, ptr %a1.first.addr.1318
  %a1.last.addr.1320 = getelementptr inbounds i32, ptr %a.bounds.1317, i32 1
  %a1.last.1321 = load i32, ptr %a1.last.addr.1320
  %t1322 = icmp eq ptr %a.data.1316, null
  br i1 %t1322, label %L404, label %L405, !prof !0
L404:
  br label %L94  ; access check (null dereference)
L405:
  ; apply Open_Sections (symbol)
  %t1324 = load i32, ptr %open_total_s12155
  %index.below.first.1325 = icmp slt i32 %t1324, 1
  %index.above.last.1326 = icmp sgt i32 %t1324, 100
  %t1327 = or i1 %index.below.first.1325, %index.above.last.1326
  br i1 %t1327, label %L406, label %L407, !prof !0
L406:
  br label %L94  ; index check failed
L407:
  %t1328 = zext i32 %t1324 to i64
  %elt.offset.1329 = sub nsw i64 %t1328, 1  ; index - A'FIRST
  %a.elt.addr.1330 = getelementptr inbounds i32, ptr %open_sections_s12153, i64 %elt.offset.1329  ; &A (I)
  %a.elt.1331 = load i32, ptr %a.elt.addr.1330  ; A (I)
  %a.last.1332 = sext i32 %a.elt.1331 to i64
  %t1333 = sext i32 %a1.first.1319 to i64
  %t1334 = sext i32 %a1.last.1321 to i64
  %index.offset.1335 = sub i64 %a.last.1332, %t1333  ; index - first
  %t1336 = sub i64 %t1334, %t1333
  %t1337 = add i64 %t1336, 1
  %t1338 = icmp slt i64 %t1337, 1
  %index.room.1339 = select i1 %t1338, i64 0, i64 %t1337  ; the elements
  %index.outside.1340 = icmp uge i64 %index.offset.1335, %index.room.1339
  br i1 %index.outside.1340, label %L408, label %L409, !prof !0
L408:
  br label %L94  ; index check failed
L409:
  %t1341 = sext i32 %a.elt.1331 to i64
  %t1342 = sext i32 %a1.first.1319 to i64
  %elt.offset.1343 = sub nsw i64 %t1341, %t1342  ; index - A'FIRST
  %a.elt.addr.1344 = getelementptr inbounds [13 x i8], ptr %a.data.1316, i64 %elt.offset.1343  ; &A (I) (composite component)
  %t1345 = getelementptr i8, ptr %a.elt.addr.1344, i64 5  ; field
  %t1346 = load i32, ptr %t1345  ; .Last
  %t1347 = icmp slt i32 %t1312, %a1.first.1276
  %t1348 = icmp sgt i32 %t1312, %a1.last.1278
  %t1349 = or i1 %t1347, %t1348
  %t1350 = icmp slt i32 %t1346, %a1.first.1276
  %t1351 = or i1 %t1349, %t1350
  %t1352 = icmp sgt i32 %t1346, %a1.last.1278
  %t1353 = or i1 %t1351, %t1352
  %t1354 = icmp sle i32 %t1312, %t1346
  %t1355 = and i1 %t1353, %t1354
  br i1 %t1355, label %L410, label %L411, !prof !0
L410:
  br label %L94  ; slice bound outside array
L411:
  %t1356 = sub i32 %t1312, %a1.first.1276
  %slice.data.1357 = getelementptr inbounds [1 x i8], ptr %a.data.1273, i32 %t1356  ; &A (slice'FIRST)
  %a1.first.addr.1359 = getelementptr inbounds i32, ptr %a.bounds.slot.1358, i32 0
  store i32 %t1312, ptr %a1.first.addr.1359
  %a1.last.addr.1360 = getelementptr inbounds i32, ptr %a.bounds.slot.1358, i32 1
  store i32 %t1346, ptr %a1.last.addr.1360
  %fat.data.1361 = insertvalue {ptr, ptr} undef, ptr %slice.data.1357, 0
  %fat.1362 = insertvalue {ptr, ptr} %fat.data.1361, ptr %a.bounds.slot.1358, 1
  ; apply S (symbol)
  %t1363 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1364 = load {ptr, ptr}, ptr %t1363
  %a.data.1365 = extractvalue {ptr, ptr} %fat.1364, 0
  %a.bounds.1366 = extractvalue {ptr, ptr} %fat.1364, 1
  %a1.first.addr.1367 = getelementptr inbounds i32, ptr %a.bounds.1366, i32 0
  %a1.first.1368 = load i32, ptr %a1.first.addr.1367
  %a1.last.addr.1369 = getelementptr inbounds i32, ptr %a.bounds.1366, i32 1
  %a1.last.1370 = load i32, ptr %a1.last.addr.1369
  %t1371 = load i32, ptr %name_first_s12172
  %t1372 = load i32, ptr %name_last_s12173
  %t1373 = icmp slt i32 %t1371, %a1.first.1368
  %t1374 = icmp sgt i32 %t1371, %a1.last.1370
  %t1375 = or i1 %t1373, %t1374
  %t1376 = icmp slt i32 %t1372, %a1.first.1368
  %t1377 = or i1 %t1375, %t1376
  %t1378 = icmp sgt i32 %t1372, %a1.last.1370
  %t1379 = or i1 %t1377, %t1378
  %t1380 = icmp sle i32 %t1371, %t1372
  %t1381 = and i1 %t1379, %t1380
  br i1 %t1381, label %L412, label %L413, !prof !0
L412:
  br label %L94  ; slice bound outside array
L413:
  %t1382 = sub i32 %t1371, %a1.first.1368
  %slice.data.1383 = getelementptr inbounds [1 x i8], ptr %a.data.1365, i32 %t1382  ; &A (slice'FIRST)
  %a1.first.addr.1385 = getelementptr inbounds i32, ptr %a.bounds.slot.1384, i32 0
  store i32 %t1371, ptr %a1.first.addr.1385
  %a1.last.addr.1386 = getelementptr inbounds i32, ptr %a.bounds.slot.1384, i32 1
  store i32 %t1372, ptr %a1.last.addr.1386
  %fat.data.1387 = insertvalue {ptr, ptr} undef, ptr %slice.data.1383, 0
  %fat.1388 = insertvalue {ptr, ptr} %fat.data.1387, ptr %a.bounds.slot.1384, 1
  %a.bounds.1389 = extractvalue {ptr, ptr} %fat.1362, 1
  %a1.first.addr.1390 = getelementptr inbounds i32, ptr %a.bounds.1389, i32 0
  %a1.first.1391 = load i32, ptr %a1.first.addr.1390
  %a1.last.addr.1392 = getelementptr inbounds i32, ptr %a.bounds.1389, i32 1
  %a1.last.1393 = load i32, ptr %a1.last.addr.1392
  %t1394 = sext i32 %a1.first.1391 to i64
  %t1395 = sext i32 %a1.last.1393 to i64
  %t1396 = sub i64 %t1395, %t1394
  %t1397 = add i64 %t1396, 1
  %t1398 = icmp sgt i64 %t1394, %t1395
  %t1399 = select i1 %t1398, i64 0, i64 %t1397
  %a.bounds.1400 = extractvalue {ptr, ptr} %fat.1388, 1
  %a1.first.addr.1401 = getelementptr inbounds i32, ptr %a.bounds.1400, i32 0
  %a1.first.1402 = load i32, ptr %a1.first.addr.1401
  %a1.last.addr.1403 = getelementptr inbounds i32, ptr %a.bounds.1400, i32 1
  %a1.last.1404 = load i32, ptr %a1.last.addr.1403
  %t1405 = sext i32 %a1.first.1402 to i64
  %t1406 = sext i32 %a1.last.1404 to i64
  %t1407 = sub i64 %t1406, %t1405
  %t1408 = add i64 %t1407, 1
  %t1409 = icmp sgt i64 %t1405, %t1406
  %t1410 = select i1 %t1409, i64 0, i64 %t1408
  %t1411 = icmp eq i64 %t1399, %t1410
  %a.data.1412 = extractvalue {ptr, ptr} %fat.1362, 0
  %a.data.1413 = extractvalue {ptr, ptr} %fat.1388, 0
  %t1414 = icmp eq i64 %t1399, 0
  %t1415 = icmp eq i64 %t1410, 0
  %t1416 = and i1 %t1414, %t1415
  store i1 %t1411, ptr %t1417
  br i1 %t1411, label %L414, label %L415
L414:
  %t1418 = call i32 @memcmp (ptr %a.data.1412, ptr %a.data.1413, i64 %t1399)
  %t1419 = icmp eq i32 %t1418, 0
  store i1 %t1419, ptr %t1417
  br label %L415
L415:
  %t1420 = load i1, ptr %t1417
  %t1421 = or i1 %t1416, %t1420
  %t1422 = xor i1 %t1421, 1
  %t1423 = zext i1 %t1422 to i8
  %t1424 = icmp ne i8 %t1423, 0
  br label %Lorelse_merge416
Lorelse_merge416:
  br label %Lorelse_done396
Lorelse_done396:
  %t1425 = phi i1 [ true, %Lorelse_check397 ], [ %t1424, %Lorelse_merge416 ]
  %t1426 = zext i1 %t1425 to i8
  %t1427 = icmp ne i8 %t1426, 0
  br i1 %t1427, label %L417, label %L418  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L417:
  ; [sparrow-templates.adb:183:28]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t1428 = load i32, ptr %tag_first_s12165
  call void @refuse_s12158(ptr %__frame_base, i32 %t1428)
  ; [sparrow-templates.adb:184:28]
  ; RETURN from Compile
  ret void
L418:
  br label %L394
  ; -- END IF
L394:
  ; [sparrow-templates.adb:186:25]
  ; CALL Add_Operation
  ; apply Add_Operation (procedure)
  %t1431 = getelementptr i8, ptr %t1430, i64 0  ; field
  store i8 5, ptr %t1431
  %t1433 = getelementptr i8, ptr %t1430, i64 1  ; field
  %t1434 = load i32, ptr %name_first_s12172
  store i32 %t1434, ptr %t1433
  %t1435 = getelementptr i8, ptr %t1430, i64 5  ; field
  %t1436 = load i32, ptr %name_last_s12173
  store i32 %t1436, ptr %t1435
  %t1437 = getelementptr i8, ptr %t1430, i64 9  ; field
  ; apply Open_Sections (symbol)
  %t1439 = load i32, ptr %open_total_s12155
  %index.below.first.1440 = icmp slt i32 %t1439, 1
  %index.above.last.1441 = icmp sgt i32 %t1439, 100
  %t1442 = or i1 %index.below.first.1440, %index.above.last.1441
  br i1 %t1442, label %L419, label %L420, !prof !0
L419:
  br label %L94  ; index check failed
L420:
  %t1443 = zext i32 %t1439 to i64
  %elt.offset.1444 = sub nsw i64 %t1443, 1  ; index - A'FIRST
  %a.elt.addr.1445 = getelementptr inbounds i32, ptr %open_sections_s12153, i64 %elt.offset.1444  ; &A (I)
  %a.elt.1446 = load i32, ptr %a.elt.addr.1445  ; A (I)
  store i32 %a.elt.1446, ptr %t1437
  call void @sparrow__templates__add_operation_s3050956520(ptr %this_s12150, ptr %t1430)
  ; [sparrow-templates.adb:188:25]
  ; ASSIGN .Partner :=
  %t1448 = getelementptr i8, ptr %this_s12150, i64 16  ; field
  %t1449 = load {ptr, ptr}, ptr %t1448  ; .Operations
  %a.data.1450 = extractvalue {ptr, ptr} %t1449, 0
  %a.bounds.1451 = extractvalue {ptr, ptr} %t1449, 1
  %a1.first.addr.1452 = getelementptr inbounds i32, ptr %a.bounds.1451, i32 0
  %a1.first.1453 = load i32, ptr %a1.first.addr.1452
  %a1.last.addr.1454 = getelementptr inbounds i32, ptr %a.bounds.1451, i32 1
  %a1.last.1455 = load i32, ptr %a1.last.addr.1454
  %t1456 = icmp eq ptr %a.data.1450, null
  br i1 %t1456, label %L421, label %L422, !prof !0
L421:
  br label %L94  ; access check (null dereference)
L422:
  ; apply Open_Sections (symbol)
  %t1458 = load i32, ptr %open_total_s12155
  %index.below.first.1459 = icmp slt i32 %t1458, 1
  %index.above.last.1460 = icmp sgt i32 %t1458, 100
  %t1461 = or i1 %index.below.first.1459, %index.above.last.1460
  br i1 %t1461, label %L423, label %L424, !prof !0
L423:
  br label %L94  ; index check failed
L424:
  %t1462 = zext i32 %t1458 to i64
  %elt.offset.1463 = sub nsw i64 %t1462, 1  ; index - A'FIRST
  %a.elt.addr.1464 = getelementptr inbounds i32, ptr %open_sections_s12153, i64 %elt.offset.1463  ; &A (I)
  %a.elt.1465 = load i32, ptr %a.elt.addr.1464  ; A (I)
  %a.last.1466 = sext i32 %a.elt.1465 to i64
  %t1467 = sext i32 %a1.first.1453 to i64
  %t1468 = sext i32 %a1.last.1455 to i64
  %index.offset.1469 = sub i64 %a.last.1466, %t1467  ; index - first
  %t1470 = sub i64 %t1468, %t1467
  %t1471 = add i64 %t1470, 1
  %t1472 = icmp slt i64 %t1471, 1
  %index.room.1473 = select i1 %t1472, i64 0, i64 %t1471  ; the elements
  %index.outside.1474 = icmp uge i64 %index.offset.1469, %index.room.1473
  br i1 %index.outside.1474, label %L425, label %L426, !prof !0
L425:
  br label %L94  ; index check failed
L426:
  %t1475 = sext i32 %a.elt.1465 to i64
  %t1476 = sext i32 %a1.first.1453 to i64
  %elt.offset.1477 = sub nsw i64 %t1475, %t1476  ; index - A'FIRST
  %a.elt.addr.1478 = getelementptr inbounds [13 x i8], ptr %a.data.1450, i64 %elt.offset.1477  ; &A (I) (composite component)
  %t1479 = getelementptr i8, ptr %a.elt.addr.1478, i64 9  ; field
  %t1481 = getelementptr i8, ptr %this_s12150, i64 32  ; field
  %t1482 = load i32, ptr %t1481  ; .Operation_Total
  store i32 %t1482, ptr %t1479  ; assignment
  ; [sparrow-templates.adb:189:25]
  ; ASSIGN Open_Total :=
  %t1483 = load i32, ptr %open_total_s12155
  %t1484 = add i32 0, 1
  %t1486 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1483, i32 %t1484)
  %t1487 = extractvalue {i32, i1} %t1486, 0
  %t1488 = extractvalue {i32, i1} %t1486, 1
  br i1 %t1488, label %L427, label %L428, !prof !0
L427:
  br label %L94  ; arithmetic overflow
L428:
  %t1492 = icmp sge i32 %t1487, 0
  %t1493 = icmp sle i32 %t1487, 2147483647
  %t1494 = and i1 %t1492, %t1493
  br i1 %t1494, label %L430, label %L429, !prof !1
L429:
  br label %L94  ; bound check
L430:
  store i32 %t1487, ptr %open_total_s12155  ; assignment
  br label %L374
  ; -- alternative #4 body (L378)
L378:
  ; [sparrow-templates.adb:191:25]
  ; CALL Add_Operation
  ; apply Add_Operation (procedure)
  %t1497 = getelementptr i8, ptr %t1496, i64 0  ; field
  %t1498 = load i8, ptr %kind_s12171
  store i8 %t1498, ptr %t1497
  %t1499 = getelementptr i8, ptr %t1496, i64 1  ; field
  %t1500 = load i32, ptr %name_first_s12172
  store i32 %t1500, ptr %t1499
  %t1501 = getelementptr i8, ptr %t1496, i64 5  ; field
  %t1502 = load i32, ptr %name_last_s12173
  store i32 %t1502, ptr %t1501
  %t1503 = getelementptr i8, ptr %t1496, i64 9  ; field
  %t1504 = add i32 0, 0
  %t1507 = icmp sge i32 %t1504, 0
  %t1508 = icmp sle i32 %t1504, 2147483647
  %t1509 = and i1 %t1507, %t1508
  br i1 %t1509, label %L432, label %L431, !prof !1
L431:
  br label %L94  ; bound check
L432:
  store i32 %t1504, ptr %t1503
  call void @sparrow__templates__add_operation_s3050956520(ptr %this_s12150, ptr %t1496)
  br label %L374
  ; -- END CASE (L374)
L374:
  ; [sparrow-templates.adb:194:19]
  ; ASSIGN Position :=
  %t1510 = load i32, ptr %after_s12176
  store i32 %t1510, ptr %position_s12156  ; assignment
  ; [sparrow-templates.adb:195:19]
  ; ASSIGN Literal_First :=
  %t1512 = load i32, ptr %after_s12176
  store i32 %t1512, ptr %literal_first_s12157  ; assignment
  br label %L108
  ; -- END IF
L108:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L103
  ; -- END LOOP (L105)
L105:
  ; [sparrow-templates.adb:199:10]
  ; CALL Add_Literal
  ; apply Add_Literal (procedure)
  %t1514 = load i32, ptr %literal_first_s12157
  %t1516 = load ptr, ptr %s__renamed_addr_s12163  ; renamed address
  %fat.1517 = load {ptr, ptr}, ptr %t1516
  %a.bounds.1518 = extractvalue {ptr, ptr} %fat.1517, 1
  %a1.last.addr.1519 = getelementptr inbounds i32, ptr %a.bounds.1518, i32 1
  %a1.last.1520 = load i32, ptr %a1.last.addr.1519
  call void @add_literal_s12160(ptr %__frame_base, i32 %t1514, i32 %a1.last.1520)
  ; [sparrow-templates.adb:201:10]
  ; IF statement
  ; -- evaluate condition
  %t1521 = load i32, ptr %open_total_s12155
  %t1522 = add i32 0, 0
  %t1523 = icmp sgt i32 %t1521, %t1522
  %t1524 = zext i1 %t1523 to i8
  %t1525 = icmp ne i8 %t1524, 0
  br i1 %t1525, label %L434, label %L435  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L434:
  ; [sparrow-templates.adb:202:13]
  ; CALL Refuse
  ; apply Refuse (procedure)
  ; apply Open_Tags (symbol)
  %t1527 = load i32, ptr %open_total_s12155
  %index.below.first.1528 = icmp slt i32 %t1527, 1
  %index.above.last.1529 = icmp sgt i32 %t1527, 100
  %t1530 = or i1 %index.below.first.1528, %index.above.last.1529
  br i1 %t1530, label %L436, label %L437, !prof !0
L436:
  br label %L94  ; index check failed
L437:
  %t1531 = zext i32 %t1527 to i64
  %elt.offset.1532 = sub nsw i64 %t1531, 1  ; index - A'FIRST
  %a.elt.addr.1533 = getelementptr inbounds i32, ptr %open_tags_s12154, i64 %elt.offset.1532  ; &A (I)
  %a.elt.1534 = load i32, ptr %a.elt.addr.1533  ; A (I)
  call void @refuse_s12158(ptr %__frame_base, i32 %a.elt.1534)
  br label %L433
L435:
  br label %L433
  ; -- END IF
L433:
  ret void
}


; ============================================================
; PROCEDURE Add_Literal (nested)
  ; [sparrow-templates.adb:59:7]
; ============================================================
define internal void @add_literal_s12160(ptr %__parent_frame, i32 %p0, i32 %p1) {
entry:
  %first_s12161 = alloca i32
  %last_s12162 = alloca i32
  %t12 = alloca [13 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L439, label %L438, !prof !1  ; stack extent probe
L438:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L439
L439:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s12150 = load ptr, ptr %t5
  store i32 %p0, ptr %first_s12161
  store i32 %p1, ptr %last_s12162
  ; [sparrow-templates.adb:60:10]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %last_s12162
  %t7 = load i32, ptr %first_s12161
  %t8 = icmp sge i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L441, label %L442  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L441:
  ; [sparrow-templates.adb:61:13]
  ; CALL Add_Operation
  ; apply Add_Operation (procedure)
  %t13 = getelementptr i8, ptr %t12, i64 0  ; field
  store i8 0, ptr %t13
  %t15 = getelementptr i8, ptr %t12, i64 1  ; field
  %t16 = load i32, ptr %first_s12161
  store i32 %t16, ptr %t15
  %t17 = getelementptr i8, ptr %t12, i64 5  ; field
  %t18 = load i32, ptr %last_s12162
  store i32 %t18, ptr %t17
  %t19 = getelementptr i8, ptr %t12, i64 9  ; field
  %t20 = add i32 0, 0
  %t23 = icmp sge i32 %t20, 0
  %t24 = icmp sle i32 %t20, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L444, label %L443, !prof !1
L443:
  br label %L445
L445:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L444:
  store i32 %t20, ptr %t19
  call void @sparrow__templates__add_operation_s3050956520(ptr %__frame.this_s12150, ptr %t12)
  br label %L440
L442:
  br label %L440
  ; -- END IF
L440:
  ret void
}


; ============================================================
; PROCEDURE Refuse (nested)
  ; [sparrow-templates.adb:53:7]
; ============================================================
define internal void @refuse_s12158(ptr %__parent_frame, i32 %p0) nounwind uwtable {
entry:
  %where_s12159 = alloca i32
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s12150 = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.valid_s12152 = load ptr, ptr %t6
  store i32 %p0, ptr %where_s12159
  ; [sparrow-templates.adb:54:10]
  ; ASSIGN .Error_At :=
  %t8 = getelementptr i8, ptr %__frame.this_s12150, i64 36  ; field
  %t9 = load i32, ptr %where_s12159
  store i32 %t9, ptr %t8  ; assignment
  ; [sparrow-templates.adb:55:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %__frame.valid_s12152  ; assignment
  ret void
}


; ============================================================
; FUNCTION Error_Position
  ; [sparrow-templates.adb:207:4]
; ============================================================
define i32 @sparrow__templates__error_position_s3188641714(ptr nonnull readonly nocapture dereferenceable(40) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12178 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates.adb:207:69]
  ; RETURN from Error_Position
  %t6 = getelementptr i8, ptr %this_s12178, i64 36  ; field
  %t7 = load i32, ptr %t6  ; .Error_At
  ret i32 %t7
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-templates.adb:209:4]
; ============================================================
define void @sparrow__templates__free_s3133166999(ptr nonnull noalias dereferenceable(40) %p0) {
entry:
  %t7 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L451, label %L450, !prof !1  ; stack extent probe
L450:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L451
L451:
  %this_s12179 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates.adb:210:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %this_s12179, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t6
  store {ptr, ptr} %t8, ptr %t7  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t7)
  %t9 = load {ptr, ptr}, ptr %t7  ; copy-out
  store {ptr, ptr} %t9, ptr %t6  ; OUT param copy-back
  ; [sparrow-templates.adb:211:7]
  ; CALL Free
  ; apply Free (procedure)
  %t11 = getelementptr i8, ptr %this_s12179, i64 16  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t11
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t14 = icmp eq ptr %a.data, null
  br i1 %t14, label %L452, label %L453
L453:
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
  %t28 = mul i64 %t27, 13  ; * element size
  %t29 = add i64 %t28, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__operation_list_access, ptr %a.bounds, i64 %t29)
  br label %L452
L452:
  store {ptr, ptr} zeroinitializer, ptr %t11
  ; [sparrow-templates.adb:212:7]
  ; ASSIGN .Operation_Total :=
  %t31 = getelementptr i8, ptr %this_s12179, i64 32  ; field
  %t32 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t32, ptr %t31  ; assignment
  ; [sparrow-templates.adb:213:7]
  ; ASSIGN .Error_At :=
  %t34 = getelementptr i8, ptr %this_s12179, i64 36  ; field
  %t35 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t35, ptr %t34  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Append_Html_Escaped
  ; [sparrow-templates.adb:219:4]
; ============================================================
define void @sparrow__templates__append_html_escaped_s3049062459(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %text_s12181 = alloca {ptr, ptr}
  %run_first_s12182 = alloca i32
  %position_s12183 = alloca i32  ; loop parameter
  %replacement_s12184 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.119 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.165 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L455, label %L454, !prof !1  ; stack extent probe
L454:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L455
L455:
  %to_s12180 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12181
  ; [sparrow-templates.adb:220:7]
  ; VAR Run_First : i32
  %t6 = load {ptr, ptr}, ptr %text_s12181
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %run_first_s12182
  ; [sparrow-templates.adb:222:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t10 = load {ptr, ptr}, ptr %text_s12181
  %a.bounds.11 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.12 = getelementptr inbounds i32, ptr %a.bounds.11, i32 0
  %a1.first.13 = load i32, ptr %a1.first.addr.12
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.11, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.13, %a1.last
  br i1 %Position.range.null, label %L459, label %L456, !prof !5  ; -> loop.exit / loop.init
L456:
  store i32 %a1.first.13, ptr %position_s12183
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L457
L457:
  %t18 = load i32, ptr %position_s12183
  ; [sparrow-templates.adb:223:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:224:13]
  ; CONST Replacement : {ptr, ptr}
  ; [sparrow-templates.adb:225:16]
  ; CASE expression
  ; -- evaluate selecting expression
  ; apply Text (symbol)
  %t19 = load {ptr, ptr}, ptr %text_s12181
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds.21 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.22 = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first.23 = load i32, ptr %a1.first.addr.22
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %t26 = load i32, ptr %position_s12183
  %t27 = sext i32 %t26 to i64
  %t28 = sext i32 %a1.first.23 to i64
  %elt.offset = sub nsw i64 %t27, %t28  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; -- dispatch 6 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %a.elt, label %L466 [ i8 38, label %L461 i8 60, label %L462 i8 62, label %L463 i8 34, label %L464 i8 39, label %L465 ]
  ; -- CASE expression alternatives
L461:
  %t32 = getelementptr [5 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  br label %L467
L467:
  br label %L460
L462:
  %t35 = getelementptr [4 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd5, 1
  br label %L468
L468:
  br label %L460
L463:
  %t38 = getelementptr [4 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd6, 1
  br label %L469
L469:
  br label %L460
L464:
  %t41 = getelementptr [6 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd7, 1
  br label %L470
L470:
  br label %L460
L465:
  %t44 = getelementptr [5 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd8, 1
  br label %L471
L471:
  br label %L460
L466:
  %t47 = getelementptr [0 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr @.bnd9, 1
  br label %L472
L472:
  br label %L460
L460:
  %t50 = phi {ptr, ptr} [ %fat, %L467 ], [ %fat.37, %L468 ], [ %fat.40, %L469 ], [ %fat.43, %L470 ], [ %fat.46, %L471 ], [ %fat.49, %L472 ]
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
  %stack.now.63 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.64 = ptrtoint ptr %stack.now.63 to i64
  %frame.reaches = sub i64 %stack.now.addr.64, %t62  ; where this frame reaches
  %stack.floor.66 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.67 = icmp ugt i64 %frame.reaches, %stack.floor.66
  br i1 %stack.fits.67, label %L474, label %L473, !prof !1  ; stack extent probe
L473:
  call void @__ada_stack_check(i64 %t62)  ; storage exhaustion check
  br label %L474
L474:
  %t68 = alloca i8, i64 %t62, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t68)
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.51, i64 %t62, i1 false)
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.54, ptr %a1.first.addr.70
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.56, ptr %a1.last.addr.71
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.73, ptr %replacement_s12184
  ; [sparrow-templates.adb:233:13]
  ; IF statement
  ; -- evaluate condition
  %t75 = load {ptr, ptr}, ptr %replacement_s12184
  %a.bounds.76 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %t81 = sext i32 %a1.first.78 to i64
  %t82 = sext i32 %a1.last.80 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = add i32 0, 0
  %t89 = sext i32 %t87 to i64
  %t88 = icmp sgt i64 %t86, %t89
  %t90 = zext i1 %t88 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L476, label %L477  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L476:
  ; [sparrow-templates.adb:234:16]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  ; apply Text (symbol)
  %t93 = load {ptr, ptr}, ptr %text_s12181
  %a.data.94 = extractvalue {ptr, ptr} %t93, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = load i32, ptr %run_first_s12182
  %t101 = load i32, ptr %position_s12183
  %t102 = add i32 0, 1
  %t104 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t101, i32 %t102)
  %t105 = extractvalue {i32, i1} %t104, 0
  %t106 = extractvalue {i32, i1} %t104, 1
  br i1 %t106, label %L478, label %L479, !prof !0
L478:
  br label %L480
L480:
  %t107 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t107)  ; arithmetic overflow
  unreachable
L479:
  %t108 = icmp slt i32 %t100, %a1.first.97
  %t109 = icmp sgt i32 %t100, %a1.last.99
  %t110 = or i1 %t108, %t109
  %t111 = icmp slt i32 %t105, %a1.first.97
  %t112 = or i1 %t110, %t111
  %t113 = icmp sgt i32 %t105, %a1.last.99
  %t114 = or i1 %t112, %t113
  %t115 = icmp sle i32 %t100, %t105
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L481, label %L482, !prof !0
L481:
  br label %L480  ; slice bound outside array
L482:
  %t117 = sub i32 %t100, %a1.first.97
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.94, i32 %t117  ; &A (slice'FIRST)
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.slot.119, i32 0
  store i32 %t100, ptr %a1.first.addr.120
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.slot.119, i32 1
  store i32 %t105, ptr %a1.last.addr.121
  %fat.data.122 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.123 = insertvalue {ptr, ptr} %fat.data.122, ptr %a.bounds.slot.119, 1
  call void @sparrow__buffers__append_text_s3049062459(ptr %to_s12180, {ptr, ptr} %fat.123)
  ; [sparrow-templates.adb:235:16]
  ; CALL Append
  ; apply Append (procedure)
  %t125 = load {ptr, ptr}, ptr %replacement_s12184
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12180, {ptr, ptr} %t125)
  ; [sparrow-templates.adb:236:16]
  ; ASSIGN Run_First :=
  %t126 = load i32, ptr %position_s12183
  %t127 = add i32 0, 1
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L483, label %L484, !prof !0
L483:
  br label %L480  ; arithmetic overflow
L484:
  %t135 = icmp sge i32 %t130, 1
  %t136 = icmp sle i32 %t130, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L486, label %L485, !prof !1
L485:
  br label %L480  ; bound check
L486:
  store i32 %t130, ptr %run_first_s12182  ; assignment
  br label %L475
L477:
  br label %L475
  ; -- END IF
L475:
  br label %L458
L458:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Position.at.last = icmp eq i32 %t18, %a1.last
  br i1 %Position.at.last, label %L459, label %L487  ; -> loop.exit / loop.inc
L487:
  %t139 = add nsw i32 %t18, 1
  store i32 %t139, ptr %position_s12183
  br label %L457
L459:
  ; [sparrow-templates.adb:240:7]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  ; apply Text (symbol)
  %t141 = load {ptr, ptr}, ptr %text_s12181
  %a.data.142 = extractvalue {ptr, ptr} %t141, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %t141, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = load i32, ptr %run_first_s12182
  %t150 = load {ptr, ptr}, ptr %text_s12181
  %a.bounds.151 = extractvalue {ptr, ptr} %t150, 1
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = icmp slt i32 %t148, %a1.first.145
  %t155 = icmp sgt i32 %t148, %a1.last.147
  %t156 = or i1 %t154, %t155
  %t157 = icmp slt i32 %a1.last.153, %a1.first.145
  %t158 = or i1 %t156, %t157
  %t159 = icmp sgt i32 %a1.last.153, %a1.last.147
  %t160 = or i1 %t158, %t159
  %t161 = icmp sle i32 %t148, %a1.last.153
  %t162 = and i1 %t160, %t161
  br i1 %t162, label %L488, label %L489, !prof !0
L488:
  br label %L480  ; slice bound outside array
L489:
  %t163 = sub i32 %t148, %a1.first.145
  %slice.data.164 = getelementptr inbounds [1 x i8], ptr %a.data.142, i32 %t163  ; &A (slice'FIRST)
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.slot.165, i32 0
  store i32 %t148, ptr %a1.first.addr.166
  %a1.last.addr.167 = getelementptr inbounds i32, ptr %a.bounds.slot.165, i32 1
  store i32 %a1.last.153, ptr %a1.last.addr.167
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %slice.data.164, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr %a.bounds.slot.165, 1
  call void @sparrow__buffers__append_text_s3049062459(ptr %to_s12180, {ptr, ptr} %fat.169)
  ret void
}


; ============================================================
; FUNCTION Resolve
  ; [sparrow-templates.adb:255:4]
; ============================================================
define i104 @sparrow__templates__resolve_s3543819985(ptr nonnull readonly dereferenceable(76) %p0, {ptr, ptr} %p1, i32 %p2, i32 %p3, ptr nonnull readonly nocapture dereferenceable(1024) %p4, i32 %p5) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %first_s12190 = alloca i32
  %last_s12191 = alloca i32
  %depth_s12193 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %dot_s12197 = alloca i32
  %result_s12198 = alloca [13 x i8], align 8  ; record type
  %part_s12199 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t90 = alloca i1  ; whether the elements agree
  %t97 = alloca [13 x i8]  ; record aggregate
  %position_s12200 = alloca i32  ; loop parameter
  %t165 = alloca [13 x i8]  ; record aggregate
  %level_s12201 = alloca i32  ; loop parameter
  %ss.mark.200 = alloca { ptr, i64, i64 }
  %ss.mark.268 = alloca { ptr, i64, i64 }
  %ss.mark.275 = alloca { ptr, i64, i64 }
  %t284 = alloca [13 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L491, label %L490, !prof !1  ; stack extent probe
L490:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L491
L491:
  ; Frame for nested function access
  %data_s12188 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %source_s12189 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p1, ptr %source_s12189
  store i32 %p2, ptr %first_s12190
  store i32 %p3, ptr %last_s12191
  %stack_s12192 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  store i32 %p5, ptr %depth_s12193
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i1 true, ptr @name_s12194.elab  ; Name body elaborated
  ; [sparrow-templates.adb:266:7]
  ; VAR Dot : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %dot_s12197
  ; [sparrow-templates.adb:267:7]
  ; VAR Result : ptr
  %t8 = getelementptr i8, ptr %result_s12198, i64 0
  call void @llvm.memset.p0.i64(ptr %t8, i8 0, i64 13, i1 false)  ; cleared
  %t9 = getelementptr i8, ptr %result_s12198, i64 0
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 0, ptr %t11
  %t12 = add i32 0, 0
  %t15 = icmp sge i32 %t12, 0
  %t16 = icmp sle i32 %t12, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L493, label %L492, !prof !1
L492:
  br label %L494
L494:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; bound check
  unreachable
L493:
  %t19 = getelementptr i8, ptr %t9, i64 1  ; Where default
  store i32 %t12, ptr %t19
  %t20 = add i32 0, 1
  %t23 = icmp sge i32 %t20, 1
  %t24 = icmp sle i32 %t20, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L496, label %L495, !prof !1
L495:
  br label %L494  ; bound check
L496:
  %t26 = getelementptr i8, ptr %t9, i64 5  ; First default
  store i32 %t20, ptr %t26
  %t27 = add i32 0, 0
  %t30 = icmp sge i32 %t27, 0
  %t31 = icmp sle i32 %t27, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L498, label %L497, !prof !1
L497:
  br label %L494  ; bound check
L498:
  %t33 = getelementptr i8, ptr %t9, i64 9  ; Last default
  store i32 %t27, ptr %t33
  ; [sparrow-templates.adb:268:7]
  ; VAR Part : i32
  ; [sparrow-templates.adb:270:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t34 = load {ptr, ptr}, ptr %source_s12189
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = load i32, ptr %first_s12190
  %t42 = load i32, ptr %last_s12191
  %t43 = icmp slt i32 %t41, %a1.first
  %t44 = icmp sgt i32 %t41, %a1.last
  %t45 = or i1 %t43, %t44
  %t46 = icmp slt i32 %t42, %a1.first
  %t47 = or i1 %t45, %t46
  %t48 = icmp sgt i32 %t42, %a1.last
  %t49 = or i1 %t47, %t48
  %t50 = icmp sle i32 %t41, %t42
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L500, label %L501, !prof !0
L500:
  br label %L494  ; slice bound outside array
L501:
  %t52 = sub i32 %t41, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t52  ; &A (slice'FIRST)
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t41, ptr %a1.first.addr.55
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t42, ptr %a1.last.addr.56
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t59 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr @.bnd10, 1
  %a.bounds.62 = extractvalue {ptr, ptr} %fat, 1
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
  %a.bounds.73 = extractvalue {ptr, ptr} %fat.61, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = sext i32 %a1.first.75 to i64
  %t79 = sext i32 %a1.last.77 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = icmp eq i64 %t72, %t83
  %a.data.85 = extractvalue {ptr, ptr} %fat, 0
  %a.data.86 = extractvalue {ptr, ptr} %fat.61, 0
  %t87 = icmp eq i64 %t72, 0
  %t88 = icmp eq i64 %t83, 0
  %t89 = and i1 %t87, %t88
  store i1 %t84, ptr %t90
  br i1 %t84, label %L502, label %L503
L502:
  %t91 = call i32 @memcmp (ptr %a.data.85, ptr %a.data.86, i64 %t72)
  %t92 = icmp eq i32 %t91, 0
  store i1 %t92, ptr %t90
  br label %L503
L503:
  %t93 = load i1, ptr %t90
  %t94 = or i1 %t89, %t93
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L504, label %L505  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L504:
  ; [sparrow-templates.adb:271:10]
  ; RETURN from Resolve
  %t98 = getelementptr i8, ptr %t97, i64 0  ; field
  ; apply Kind_Of (function)
  ; apply Stack (symbol)
  %t101 = load i32, ptr %depth_s12193
  %index.below.first = icmp slt i32 %t101, 1
  %index.above.last = icmp sgt i32 %t101, 256
  %t104 = or i1 %index.below.first, %index.above.last
  br i1 %t104, label %L506, label %L507, !prof !0
L506:
  br label %L494  ; index check failed
L507:
  %t105 = zext i32 %t101 to i64
  %elt.offset = sub nsw i64 %t105, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %stack_s12192, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  %t109 = getelementptr [1 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %t109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr @.bnd11, 1
  %t112 = call i8 @sparrow__templates__kind_of_s3282852989(ptr %data_s12188, i32 %a.elt, {ptr, ptr} %fat.111)
  store i8 %t112, ptr %t98
  %t113 = getelementptr i8, ptr %t97, i64 1  ; field
  ; apply Stack (symbol)
  %t115 = load i32, ptr %depth_s12193
  %index.below.first.116 = icmp slt i32 %t115, 1
  %index.above.last.117 = icmp sgt i32 %t115, 256
  %t118 = or i1 %index.below.first.116, %index.above.last.117
  br i1 %t118, label %L508, label %L509, !prof !0
L508:
  br label %L494  ; index check failed
L509:
  %t119 = zext i32 %t115 to i64
  %elt.offset.120 = sub nsw i64 %t119, 1  ; index - A'FIRST
  %a.elt.addr.121 = getelementptr inbounds i32, ptr %stack_s12192, i64 %elt.offset.120  ; &A (I)
  %a.elt.122 = load i32, ptr %a.elt.addr.121  ; A (I)
  store i32 %a.elt.122, ptr %t113
  %t123 = getelementptr i8, ptr %t97, i64 5  ; field
  %t124 = load i32, ptr %first_s12190
  store i32 %t124, ptr %t123
  %t125 = getelementptr i8, ptr %t97, i64 9  ; field
  %t126 = load i32, ptr %last_s12191
  store i32 %t126, ptr %t125
  %t127 = load i104, ptr %t97, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i104 %t127
L505:
  br label %L499
  ; -- END IF
L499:
  ; [sparrow-templates.adb:274:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t129 = load i32, ptr %first_s12190
  %t130 = load i32, ptr %last_s12191
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %t129, %t130
  br i1 %Position.range.null, label %L513, label %L510, !prof !5  ; -> loop.exit / loop.init
L510:
  store i32 %t129, ptr %position_s12200
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L511
L511:
  %t133 = load i32, ptr %position_s12200
  ; [sparrow-templates.adb:275:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t134 = load {ptr, ptr}, ptr %source_s12189
  %a.data.135 = extractvalue {ptr, ptr} %t134, 0
  %a.bounds.136 = extractvalue {ptr, ptr} %t134, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %t141 = load i32, ptr %position_s12200
  %a.last = sext i32 %t141 to i64
  %t143 = sext i32 %a1.first.138 to i64
  %t144 = sext i32 %a1.last.140 to i64
  %index.offset = sub i64 %a.last, %t143  ; index - first
  %t146 = sub i64 %t144, %t143
  %t147 = add i64 %t146, 1
  %t148 = icmp slt i64 %t147, 1
  %index.room = select i1 %t148, i64 0, i64 %t147  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L515, label %L516, !prof !0
L515:
  br label %L494  ; index check failed
L516:
  %t151 = sext i32 %t141 to i64
  %t152 = sext i32 %a1.first.138 to i64
  %elt.offset.153 = sub nsw i64 %t151, %t152  ; index - A'FIRST
  %a.elt.addr.154 = getelementptr inbounds i8, ptr %a.data.135, i64 %elt.offset.153  ; &A (I)
  %a.elt.155 = load i8, ptr %a.elt.addr.154  ; A (I)
  %t156 = add i8 0, 46
  %t157 = icmp eq i8 %a.elt.155, %t156
  %t158 = zext i1 %t157 to i8
  %t159 = icmp ne i8 %t158, 0
  br i1 %t159, label %L517, label %L518  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L517:
  ; [sparrow-templates.adb:276:13]
  ; ASSIGN Dot :=
  %t160 = load i32, ptr %position_s12200
  store i32 %t160, ptr %dot_s12197  ; assignment
  ; [sparrow-templates.adb:277:13]
  ; EXIT (innermost loop)
  br label %L513  ; unconditional exit
L518:
  br label %L514
  ; -- END IF
L514:
  br label %L512
L512:
  %Position.at.last = icmp eq i32 %t133, %t130
  br i1 %Position.at.last, label %L513, label %L519  ; -> loop.exit / loop.inc
L519:
  %t163 = add nsw i32 %t133, 1
  store i32 %t163, ptr %position_s12200
  br label %L511
L513:
  ; [sparrow-templates.adb:282:7]
  ; ASSIGN Result :=
  %t166 = getelementptr i8, ptr %t165, i64 0  ; field
  store i8 0, ptr %t166
  %t168 = getelementptr i8, ptr %t165, i64 1  ; field
  ; apply Stack (symbol)
  %t170 = load i32, ptr %depth_s12193
  %index.below.first.171 = icmp slt i32 %t170, 1
  %index.above.last.172 = icmp sgt i32 %t170, 256
  %t173 = or i1 %index.below.first.171, %index.above.last.172
  br i1 %t173, label %L520, label %L521, !prof !0
L520:
  br label %L494  ; index check failed
L521:
  %t174 = zext i32 %t170 to i64
  %elt.offset.175 = sub nsw i64 %t174, 1  ; index - A'FIRST
  %a.elt.addr.176 = getelementptr inbounds i32, ptr %stack_s12192, i64 %elt.offset.175  ; &A (I)
  %a.elt.177 = load i32, ptr %a.elt.addr.176  ; A (I)
  store i32 %a.elt.177, ptr %t168
  %t178 = getelementptr i8, ptr %t165, i64 5  ; field
  %t179 = load i32, ptr %first_s12190
  store i32 %t179, ptr %t178
  %t180 = getelementptr i8, ptr %t165, i64 9  ; field
  ; [sparrow-templates.adb:282:83]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t181 = load i32, ptr %dot_s12197
  %t182 = add i32 0, 0
  %t183 = icmp eq i32 %t181, %t182
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br i1 %t185, label %L523, label %L524  ; IF expression condition
L523:
  %t186 = load i32, ptr %last_s12191
  br label %L525
L525:
  br label %L522
L524:
  %t187 = load i32, ptr %dot_s12197
  %t188 = add i32 0, 1
  %t190 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t187, i32 %t188)
  %t191 = extractvalue {i32, i1} %t190, 0
  %t192 = extractvalue {i32, i1} %t190, 1
  br i1 %t192, label %L526, label %L527, !prof !0
L526:
  br label %L494  ; arithmetic overflow
L527:
  br label %L528
L528:
  br label %L522
L522:
  %t193 = phi i32 [ %t186, %L525 ], [ %t191, %L528 ]
  store i32 %t193, ptr %t180
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12198, ptr %t165, i64 13, i1 false)
  ; [sparrow-templates.adb:283:7]
  ; FOR Level IN REVERSE ... LOOP
  ; -- storage for loop parameter Level
  ; -- compute range bounds
  %t195 = add i32 0, 1
  %t196 = load i32, ptr %depth_s12193
  ; -- loop.entry: no iteration at all if the range is null
  %Level.range.null = icmp sgt i32 %t195, %t196
  br i1 %Level.range.null, label %L532, label %L529, !prof !5  ; -> loop.exit / loop.init
L529:
  store i32 %t196, ptr %level_s12201
  %iteration.mark.198 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L530
L530:
  %t199 = load i32, ptr %level_s12201
  %ss.mark.entry.201 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.201, ptr %ss.mark.200
  ; [sparrow-templates.adb:284:10]
  ; ASSIGN .Kind :=
  %t203 = getelementptr i8, ptr %result_s12198, i64 0  ; field
  ; apply Kind_Of (function)
  ; apply Stack (symbol)
  %t206 = load i32, ptr %level_s12201
  %index.below.first.207 = icmp slt i32 %t206, 1
  %index.above.last.208 = icmp sgt i32 %t206, 256
  %t209 = or i1 %index.below.first.207, %index.above.last.208
  br i1 %t209, label %L533, label %L534, !prof !0
L533:
  br label %L494  ; index check failed
L534:
  %t210 = zext i32 %t206 to i64
  %elt.offset.211 = sub nsw i64 %t210, 1  ; index - A'FIRST
  %a.elt.addr.212 = getelementptr inbounds i32, ptr %stack_s12192, i64 %elt.offset.211  ; &A (I)
  %a.elt.213 = load i32, ptr %a.elt.addr.212  ; A (I)
  ; apply Name (function)
  %t215 = getelementptr i8, ptr %result_s12198, i64 5  ; field
  %t216 = load i32, ptr %t215  ; .First
  %t218 = getelementptr i8, ptr %result_s12198, i64 9  ; field
  %t219 = load i32, ptr %t218  ; .Last
  %t220 = call {ptr, ptr} @name_s12194(ptr %__frame_base, i32 %t216, i32 %t219)
  %t221 = call i8 @sparrow__templates__kind_of_s3282852989(ptr %data_s12188, i32 %a.elt.213, {ptr, ptr} %t220)
  ; bound check omitted: the operands confine the value to Value_Kind
  store i8 %t221, ptr %t203  ; assignment
  ; [sparrow-templates.adb:285:10]
  ; IF statement
  ; -- evaluate condition
  %t223 = getelementptr i8, ptr %result_s12198, i64 0  ; field
  %t224 = load i8, ptr %t223  ; .Kind
  %t226 = icmp ne i8 %t224, 0
  %t227 = zext i1 %t226 to i8
  %t228 = icmp ne i8 %t227, 0
  br i1 %t228, label %L536, label %L537  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L536:
  ; [sparrow-templates.adb:286:13]
  ; ASSIGN .Where :=
  %t230 = getelementptr i8, ptr %result_s12198, i64 1  ; field
  ; apply Stack (symbol)
  %t232 = load i32, ptr %level_s12201
  %index.below.first.233 = icmp slt i32 %t232, 1
  %index.above.last.234 = icmp sgt i32 %t232, 256
  %t235 = or i1 %index.below.first.233, %index.above.last.234
  br i1 %t235, label %L538, label %L539, !prof !0
L538:
  br label %L494  ; index check failed
L539:
  %t236 = zext i32 %t232 to i64
  %elt.offset.237 = sub nsw i64 %t236, 1  ; index - A'FIRST
  %a.elt.addr.238 = getelementptr inbounds i32, ptr %stack_s12192, i64 %elt.offset.237  ; &A (I)
  %a.elt.239 = load i32, ptr %a.elt.addr.238  ; A (I)
  ; bound check omitted: the operands confine the value to Scope
  store i32 %a.elt.239, ptr %t230  ; assignment
  ; [sparrow-templates.adb:287:13]
  ; EXIT (innermost loop)
  br label %L532  ; unconditional exit
L537:
  br label %L535
  ; -- END IF
L535:
  %ss.mark.held.240 = load { ptr, i64, i64 }, ptr %ss.mark.200
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.240)  ; secondary stack master left
  br label %L531
L531:
  %Level.at.last = icmp eq i32 %t199, %t195
  br i1 %Level.at.last, label %L532, label %L540  ; -> loop.exit / loop.inc
L540:
  %t242 = sub nsw i32 %t199, 1
  store i32 %t242, ptr %level_s12201
  br label %L530
L532:
  ; [sparrow-templates.adb:292:7]
  ; ASSIGN Part :=
  ; [sparrow-templates.adb:292:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t243 = load i32, ptr %dot_s12197
  %t244 = add i32 0, 0
  %t245 = icmp eq i32 %t243, %t244
  %t246 = zext i1 %t245 to i8
  %t247 = icmp ne i8 %t246, 0
  br i1 %t247, label %L542, label %L543  ; IF expression condition
L542:
  %t248 = load i32, ptr %last_s12191
  %t249 = add i32 0, 1
  %t251 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t248, i32 %t249)
  %t252 = extractvalue {i32, i1} %t251, 0
  %t253 = extractvalue {i32, i1} %t251, 1
  br i1 %t253, label %L544, label %L545, !prof !0
L544:
  br label %L494  ; arithmetic overflow
L545:
  br label %L546
L546:
  br label %L541
L543:
  %t254 = load i32, ptr %dot_s12197
  %t255 = add i32 0, 1
  %t257 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t254, i32 %t255)
  %t258 = extractvalue {i32, i1} %t257, 0
  %t259 = extractvalue {i32, i1} %t257, 1
  br i1 %t259, label %L547, label %L548, !prof !0
L547:
  br label %L494  ; arithmetic overflow
L548:
  br label %L549
L549:
  br label %L541
L541:
  %t260 = phi i32 [ %t252, %L546 ], [ %t258, %L549 ]
  %t264 = icmp sge i32 %t260, 1
  %t265 = icmp sle i32 %t260, 2147483647
  %t266 = and i1 %t264, %t265
  br i1 %t266, label %L551, label %L550, !prof !1
L550:
  br label %L494  ; bound check
L551:
  store i32 %t260, ptr %part_s12199  ; assignment
  ; [sparrow-templates.adb:293:7]
  ; LOOP (anonymous)
  %iteration.mark.267 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L552
  ; -- loop header (L552)
L552:
  %ss.mark.entry.269 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.269, ptr %ss.mark.268
  ; -- WHILE condition
  %t270 = load i32, ptr %part_s12199
  %t271 = load i32, ptr %last_s12191
  %t272 = icmp sle i32 %t270, %t271
  %t273 = zext i1 %t272 to i8
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L553, label %L554  ; WHILE cond -> body/exit
  ; -- loop body (L553)
L553:
  %ss.mark.entry.276 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.276, ptr %ss.mark.275
  ; [sparrow-templates.adb:294:10]
  ; IF statement
  ; -- evaluate condition
  %t278 = getelementptr i8, ptr %result_s12198, i64 0  ; field
  %t279 = load i8, ptr %t278  ; .Kind
  %t281 = icmp ne i8 %t279, 5
  %t282 = zext i1 %t281 to i8
  %t283 = icmp ne i8 %t282, 0
  br i1 %t283, label %L556, label %L557  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L556:
  ; [sparrow-templates.adb:295:13]
  ; RETURN from Resolve
  %t285 = getelementptr i8, ptr %t284, i64 0  ; field
  store i8 0, ptr %t285
  %t287 = getelementptr i8, ptr %t284, i64 1  ; field
  %t288 = add i32 0, 0
  %t291 = icmp sge i32 %t288, 0
  %t292 = icmp sle i32 %t288, 2147483647
  %t293 = and i1 %t291, %t292
  br i1 %t293, label %L559, label %L558, !prof !1
L558:
  br label %L494  ; bound check
L559:
  store i32 %t288, ptr %t287
  %t294 = getelementptr i8, ptr %t284, i64 5  ; field
  %t295 = add i32 0, 1
  %t298 = icmp sge i32 %t295, 1
  %t299 = icmp sle i32 %t295, 2147483647
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L561, label %L560, !prof !1
L560:
  br label %L494  ; bound check
L561:
  store i32 %t295, ptr %t294
  %t301 = getelementptr i8, ptr %t284, i64 9  ; field
  %t302 = add i32 0, 0
  %t305 = icmp sge i32 %t302, 0
  %t306 = icmp sle i32 %t302, 2147483647
  %t307 = and i1 %t305, %t306
  br i1 %t307, label %L563, label %L562, !prof !1
L562:
  br label %L494  ; bound check
L563:
  store i32 %t302, ptr %t301
  %t308 = load i104, ptr %t284, align 1  ; the result travels in registers
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; leaving every secondary stack master
  ret i104 %t308
L557:
  br label %L555
  ; -- END IF
L555:
  ; [sparrow-templates.adb:297:10]
  ; ASSIGN .Where :=
  %t311 = getelementptr i8, ptr %result_s12198, i64 1  ; field
  ; apply Item (function)
  %t314 = getelementptr i8, ptr %result_s12198, i64 1  ; field
  %t315 = load i32, ptr %t314  ; .Where
  ; apply Name (function)
  %t317 = getelementptr i8, ptr %result_s12198, i64 5  ; field
  %t318 = load i32, ptr %t317  ; .First
  %t320 = getelementptr i8, ptr %result_s12198, i64 9  ; field
  %t321 = load i32, ptr %t320  ; .Last
  %t322 = call {ptr, ptr} @name_s12194(ptr %__frame_base, i32 %t318, i32 %t321)
  %t323 = add i32 0, 1
  %t326 = icmp sge i32 %t323, 1
  %t327 = icmp sle i32 %t323, 2147483647
  %t328 = and i1 %t326, %t327
  br i1 %t328, label %L565, label %L564, !prof !1
L564:
  br label %L494  ; bound check
L565:
  %t329 = call i32 @sparrow__templates__item_s3723910168(ptr %data_s12188, i32 %t315, {ptr, ptr} %t322, i32 %t323)
  ; bound check omitted: the operands confine the value to Scope
  store i32 %t329, ptr %t311  ; assignment
  ; [sparrow-templates.adb:298:10]
  ; ASSIGN Dot :=
  %t330 = load i32, ptr %part_s12199
  store i32 %t330, ptr %dot_s12197  ; assignment
  ; [sparrow-templates.adb:299:10]
  ; LOOP (anonymous)
  %iteration.mark.332 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L566
  ; -- loop header (L566)
L566:
  ; -- WHILE condition
  %t333 = load i32, ptr %dot_s12197
  %t334 = load i32, ptr %last_s12191
  %t335 = icmp sle i32 %t333, %t334
  %t336 = zext i1 %t335 to i8
  %t337 = icmp ne i8 %t336, 0
  br label %Landthen_check571
Landthen_check571:
  br i1 %t337, label %Landthen_right569, label %Landthen_done570
Landthen_right569:
  ; apply Source (symbol)
  %t338 = load {ptr, ptr}, ptr %source_s12189
  %a.data.339 = extractvalue {ptr, ptr} %t338, 0
  %a.bounds.340 = extractvalue {ptr, ptr} %t338, 1
  %a1.first.addr.341 = getelementptr inbounds i32, ptr %a.bounds.340, i32 0
  %a1.first.342 = load i32, ptr %a1.first.addr.341
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.340, i32 1
  %a1.last.344 = load i32, ptr %a1.last.addr.343
  %t345 = load i32, ptr %dot_s12197
  %a.last.346 = sext i32 %t345 to i64
  %t347 = sext i32 %a1.first.342 to i64
  %t348 = sext i32 %a1.last.344 to i64
  %index.offset.349 = sub i64 %a.last.346, %t347  ; index - first
  %t350 = sub i64 %t348, %t347
  %t351 = add i64 %t350, 1
  %t352 = icmp slt i64 %t351, 1
  %index.room.353 = select i1 %t352, i64 0, i64 %t351  ; the elements
  %index.outside.354 = icmp uge i64 %index.offset.349, %index.room.353
  br i1 %index.outside.354, label %L572, label %L573, !prof !0
L572:
  br label %L494  ; index check failed
L573:
  %t355 = sext i32 %t345 to i64
  %t356 = sext i32 %a1.first.342 to i64
  %elt.offset.357 = sub nsw i64 %t355, %t356  ; index - A'FIRST
  %a.elt.addr.358 = getelementptr inbounds i8, ptr %a.data.339, i64 %elt.offset.357  ; &A (I)
  %a.elt.359 = load i8, ptr %a.elt.addr.358  ; A (I)
  %t360 = add i8 0, 46
  %t361 = icmp ne i8 %a.elt.359, %t360
  %t362 = zext i1 %t361 to i8
  %t363 = icmp ne i8 %t362, 0
  br label %Landthen_merge574
Landthen_merge574:
  br label %Landthen_done570
Landthen_done570:
  %t364 = phi i1 [ false, %Landthen_check571 ], [ %t363, %Landthen_merge574 ]
  %t365 = zext i1 %t364 to i8
  %t366 = icmp ne i8 %t365, 0
  br i1 %t366, label %L567, label %L568  ; WHILE cond -> body/exit
  ; -- loop body (L567)
L567:
  ; [sparrow-templates.adb:300:13]
  ; ASSIGN Dot :=
  %t367 = load i32, ptr %dot_s12197
  %t368 = add i32 0, 1
  %t370 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t367, i32 %t368)
  %t371 = extractvalue {i32, i1} %t370, 0
  %t372 = extractvalue {i32, i1} %t370, 1
  br i1 %t372, label %L575, label %L576, !prof !0
L575:
  br label %L494  ; arithmetic overflow
L576:
  %t376 = icmp sge i32 %t371, 0
  %t377 = icmp sle i32 %t371, 2147483647
  %t378 = and i1 %t376, %t377
  br i1 %t378, label %L578, label %L577, !prof !1
L577:
  br label %L494  ; bound check
L578:
  store i32 %t371, ptr %dot_s12197  ; assignment
  ; -- back to loop header
  br label %L566
  ; -- END LOOP (L568)
L568:
  ; [sparrow-templates.adb:302:10]
  ; ASSIGN .First :=
  %t380 = getelementptr i8, ptr %result_s12198, i64 5  ; field
  %t381 = load i32, ptr %part_s12199
  store i32 %t381, ptr %t380  ; assignment
  ; [sparrow-templates.adb:303:10]
  ; ASSIGN .Last :=
  %t383 = getelementptr i8, ptr %result_s12198, i64 9  ; field
  %t384 = load i32, ptr %dot_s12197
  %t385 = add i32 0, 1
  %t387 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t384, i32 %t385)
  %t388 = extractvalue {i32, i1} %t387, 0
  %t389 = extractvalue {i32, i1} %t387, 1
  br i1 %t389, label %L579, label %L580, !prof !0
L579:
  br label %L494  ; arithmetic overflow
L580:
  %t392 = icmp sge i32 %t388, 0
  %t393 = icmp sle i32 %t388, 2147483647
  %t394 = and i1 %t392, %t393
  br i1 %t394, label %L582, label %L581, !prof !1
L581:
  br label %L494  ; bound check
L582:
  store i32 %t388, ptr %t383  ; assignment
  ; [sparrow-templates.adb:304:10]
  ; ASSIGN .Kind :=
  %t396 = getelementptr i8, ptr %result_s12198, i64 0  ; field
  ; apply Kind_Of (function)
  %t399 = getelementptr i8, ptr %result_s12198, i64 1  ; field
  %t400 = load i32, ptr %t399  ; .Where
  ; apply Name (function)
  %t402 = getelementptr i8, ptr %result_s12198, i64 5  ; field
  %t403 = load i32, ptr %t402  ; .First
  %t405 = getelementptr i8, ptr %result_s12198, i64 9  ; field
  %t406 = load i32, ptr %t405  ; .Last
  %t407 = call {ptr, ptr} @name_s12194(ptr %__frame_base, i32 %t403, i32 %t406)
  %t408 = call i8 @sparrow__templates__kind_of_s3282852989(ptr %data_s12188, i32 %t400, {ptr, ptr} %t407)
  ; bound check omitted: the operands confine the value to Value_Kind
  store i8 %t408, ptr %t396  ; assignment
  ; [sparrow-templates.adb:305:10]
  ; ASSIGN Part :=
  %t409 = load i32, ptr %dot_s12197
  %t410 = add i32 0, 1
  %t412 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t409, i32 %t410)
  %t413 = extractvalue {i32, i1} %t412, 0
  %t414 = extractvalue {i32, i1} %t412, 1
  br i1 %t414, label %L583, label %L584, !prof !0
L583:
  br label %L494  ; arithmetic overflow
L584:
  %t418 = icmp sge i32 %t413, 1
  %t419 = icmp sle i32 %t413, 2147483647
  %t420 = and i1 %t418, %t419
  br i1 %t420, label %L586, label %L585, !prof !1
L585:
  br label %L494  ; bound check
L586:
  store i32 %t413, ptr %part_s12199  ; assignment
  %ss.mark.held.421 = load { ptr, i64, i64 }, ptr %ss.mark.275
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.421)  ; secondary stack master left
  %ss.mark.held.422 = load { ptr, i64, i64 }, ptr %ss.mark.268
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.422)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L552
  ; -- END LOOP (L554)
L554:
  %ss.mark.held.423 = load { ptr, i64, i64 }, ptr %ss.mark.268
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.423)  ; secondary stack master left
  ; [sparrow-templates.adb:307:7]
  ; RETURN from Resolve
  %t425 = load i104, ptr %result_s12198, align 1  ; the result travels in registers
  %ss.mark.held.426 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.426)  ; leaving every secondary stack master
  ret i104 %t425
}


; ============================================================
; FUNCTION Name (nested)
  ; [sparrow-templates.adb:264:7]
; ============================================================
define internal {ptr, ptr} @name_s12194(ptr %__parent_frame, i32 %p0, i32 %p1) inlinehint {
entry:
  %from_s12195 = alloca i32
  %to_s12196 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %__frame.source_s12189 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %from_s12195
  store i32 %p1, ptr %to_s12196
  ; [sparrow-templates.adb:264:71]
  ; RETURN from Name
  ; apply Str_UTF8 (type conversion)
  ; apply Source (symbol)
  %t5 = load {ptr, ptr}, ptr %__frame.source_s12189
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = load i32, ptr %from_s12195
  %t13 = load i32, ptr %to_s12196
  %t14 = icmp slt i32 %t12, %a1.first
  %t15 = icmp sgt i32 %t12, %a1.last
  %t16 = or i1 %t14, %t15
  %t17 = icmp slt i32 %t13, %a1.first
  %t18 = or i1 %t16, %t17
  %t19 = icmp sgt i32 %t13, %a1.last
  %t20 = or i1 %t18, %t19
  %t21 = icmp sle i32 %t12, %t13
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L589, label %L590, !prof !0
L589:
  br label %L591
L591:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; slice bound outside array
  unreachable
L590:
  %t24 = sub i32 %t12, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t24  ; &A (slice'FIRST)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t12, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t13, ptr %a1.last.addr.28
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.31 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t38 = icmp sle i32 %a1.first.33, %a1.last.35
  %t39 = icmp slt i32 %a1.first.33, 1
  %t40 = icmp sgt i32 %a1.first.33, 2147483647
  %t41 = or i1 %t39, %t40  ; low bound outside index subtype
  %t42 = icmp slt i32 %a1.last.35, 1
  %t43 = icmp sgt i32 %a1.last.35, 2147483647
  %t44 = or i1 %t42, %t43  ; high bound outside index subtype
  %t45 = or i1 %t41, %t44
  %t46 = and i1 %t38, %t45  ; non-null dim bound outside index subtype
  br i1 %t46, label %L592, label %L593, !prof !0
L592:
  br label %L591  ; array bound outside target index subtype
L593:
  %a.data.47 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = sext i32 %a1.first.50 to i64
  %t54 = sext i32 %a1.last.52 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = mul i64 %t58, 1
  %a.block.bytes = add i64 %t59, 8  ; bounds and elements together
  %a.bounds.61 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.62 = getelementptr i8, ptr %a.bounds.61, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.61, ptr %a.bounds.48, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.62, ptr %a.data.47, i64 %t59, i1 false)
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %a.data.62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr %a.bounds.61, 1
  ret {ptr, ptr} %fat.64
}


; ============================================================
; FUNCTION Find
  ; [sparrow-templates.adb:319:4]
; ============================================================
define ptr @sparrow__templates__find_s2478724661(ptr nonnull readonly dereferenceable(20) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12205 = alloca {ptr, ptr}
  %index_s12206 = alloca i32  ; loop parameter
  %t71 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L595, label %L594, !prof !1  ; stack extent probe
L594:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L595
L595:
  %this_s12204 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12205
  ; [sparrow-templates.adb:320:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t7 = getelementptr i8, ptr %this_s12204, i64 16  ; field
  %t8 = load i32, ptr %t7  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t8
  br i1 %Index.range.null, label %L599, label %L596, !prof !5  ; -> loop.exit / loop.init
L596:
  store i32 %t5, ptr %index_s12206
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L597
L597:
  %t11 = load i32, ptr %index_s12206
  ; [sparrow-templates.adb:321:10]
  ; IF statement
  ; -- evaluate condition
  %t13 = getelementptr i8, ptr %this_s12204, i64 0  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Items
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L601, label %L602, !prof !0
L601:
  br label %L603
L603:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access check (null dereference)
  unreachable
L602:
  %t23 = load i32, ptr %index_s12206
  %a.last = sext i32 %t23 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L604, label %L605, !prof !0
L604:
  br label %L603  ; index check failed
L605:
  %t33 = sext i32 %t23 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t37 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t38 = load {ptr, ptr}, ptr %t37  ; .Name
  %a.data.40 = extractvalue {ptr, ptr} %t38, 0
  %t41 = icmp eq ptr %a.data.40, null
  br i1 %t41, label %L606, label %L607, !prof !0
L606:
  br label %L603  ; access check (null dereference)
L607:
  %t42 = load {ptr, ptr}, ptr %name_s12205
  %a.bounds.43 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = sext i32 %a1.first.45 to i64
  %t49 = sext i32 %a1.last.47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %a.bounds.54 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = sext i32 %a1.first.56 to i64
  %t60 = sext i32 %a1.last.58 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = icmp eq i64 %t53, %t64
  %a.data.66 = extractvalue {ptr, ptr} %t38, 0
  %a.data.67 = extractvalue {ptr, ptr} %t42, 0
  %t68 = icmp eq i64 %t53, 0
  %t69 = icmp eq i64 %t64, 0
  %t70 = and i1 %t68, %t69
  store i1 %t65, ptr %t71
  br i1 %t65, label %L608, label %L609
L608:
  %t72 = call i32 @memcmp (ptr %a.data.66, ptr %a.data.67, i64 %t53)
  %t73 = icmp eq i32 %t72, 0
  store i1 %t73, ptr %t71
  br label %L609
L609:
  %t74 = load i1, ptr %t71
  %t75 = or i1 %t70, %t74
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br i1 %t77, label %L610, label %L611  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L610:
  ; [sparrow-templates.adb:322:13]
  ; RETURN from Find
  %t79 = getelementptr i8, ptr %this_s12204, i64 0  ; field
  %t80 = load {ptr, ptr}, ptr %t79  ; .Items
  %a.data.81 = extractvalue {ptr, ptr} %t80, 0
  %a.bounds.82 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = icmp eq ptr %a.data.81, null
  br i1 %t87, label %L612, label %L613, !prof !0
L612:
  br label %L603  ; access check (null dereference)
L613:
  %t88 = load i32, ptr %index_s12206
  %a.last.89 = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first.84 to i64
  %t91 = sext i32 %a1.last.86 to i64
  %index.offset.92 = sub i64 %a.last.89, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room.96 = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside.97 = icmp uge i64 %index.offset.92, %index.room.96
  br i1 %index.outside.97, label %L614, label %L615, !prof !0
L614:
  br label %L603  ; index check failed
L615:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first.84 to i64
  %elt.offset.100 = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr.101 = getelementptr inbounds [24 x i8], ptr %a.data.81, i64 %elt.offset.100  ; &A (I) (composite component)
  %t102 = getelementptr i8, ptr %a.elt.addr.101, i64 16  ; field
  %t103 = load ptr, ptr %t102  ; .Item
  ret ptr %t103
L611:
  br label %L600
  ; -- END IF
L600:
  br label %L598
L598:
  %Index.at.last = icmp eq i32 %t11, %t8
  br i1 %Index.at.last, label %L599, label %L616  ; -> loop.exit / loop.inc
L616:
  %t105 = add nsw i32 %t11, 1
  store i32 %t105, ptr %index_s12206
  br label %L597
L599:
  ; [sparrow-templates.adb:325:7]
  ; RETURN from Find
  %t106 = inttoptr i64 0 to ptr
  ret ptr %t106
}


; ============================================================
; PROCEDURE Render_Range
  ; [sparrow-templates.adb:329:4]
; ============================================================
define void @sparrow__templates__render_range_s3932101485(ptr nonnull readonly nocapture dereferenceable(40) %p0, i32 %p1, i32 %p2, ptr %p3, ptr nonnull readonly dereferenceable(76) %p4, ptr nonnull noalias nocapture dereferenceable(1024) %p5, i32 %p6, ptr nonnull noalias dereferenceable(21) %p7, i32 %p8) {
entry:
  %from_s12209 = alloca i32
  %to_s12210 = alloca i32
  %partials_s12211 = alloca ptr
  %depth_s12214 = alloca i32
  %nesting_s12216 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %s__renamed_addr_s12217 = alloca ptr  ; renamed address slot
  %t14 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %index_s12219 = alloca i32
  %ss.mark.17 = alloca { ptr, i64, i64 }
  %ss.mark.24 = alloca { ptr, i64, i64 }
  %ss.mark.26 = alloca { ptr, i64, i64 }
  %item_s12220 = alloca [13 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.100 = alloca { ptr, i64, i64 }
  %found_s12221 = alloca [13 x i8], align 8  ; record type
  %t115 = alloca i104, align 8  ; the result came back as a value
  %value_s12222 = alloca [21 x i8], align 8  ; record type
  %a.bounds.slot.168 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.219 = alloca [2 x i32]  ; bounds for 1 dims
  %found_s12223 = alloca [13 x i8], align 8  ; record type
  %t291 = alloca i104, align 8  ; the result came back as a value
  %name_s12224 = alloca {ptr, ptr}
  %a.bounds.slot.318 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.357 = alloca [2 x i32]  ; bounds for 1 dims
  %count_s12225 = alloca i32
  %t365 = alloca i1  ; membership choices
  %empty_s12226 = alloca i8, align 4
  %t392 = alloca i1  ; membership choices
  %t463 = alloca i1  ; membership choices
  %number_s12227 = alloca i32  ; loop parameter
  %t548 = alloca i1  ; membership choices
  %included_s12228 = alloca ptr, align 8
  %a.bounds.slot.652 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L618, label %L617, !prof !1  ; stack extent probe
L617:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L618
L618:
  %this_s12208 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %from_s12209
  store i32 %p2, ptr %to_s12210
  store ptr %p3, ptr %partials_s12211
  %data_s12212 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %stack_s12213 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  store i32 %p6, ptr %depth_s12214
  %into_s12215 = getelementptr i8, ptr %p7, i64 0  ; by-ref param
  store i32 %p8, ptr %nesting_s12216
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = getelementptr i8, ptr %this_s12208, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Source
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %t12 = icmp eq ptr %a.data, null
  br i1 %t12, label %L619, label %L620, !prof !0
L619:
  br label %L621
L621:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; access check (null dereference)
  unreachable
L620:
  store {ptr, ptr} %t9, ptr %t14
  store ptr %t14, ptr %s__renamed_addr_s12217
  ; [sparrow-templates.adb:340:7]
  ; VAR Index : i32
  %t15 = load i32, ptr %from_s12209
  store i32 %t15, ptr %index_s12219
  ; [sparrow-templates.adb:342:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L622
  ; -- loop header (L622)
L622:
  %ss.mark.entry.18 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.18, ptr %ss.mark.17
  ; -- WHILE condition
  %t19 = load i32, ptr %index_s12219
  %t20 = load i32, ptr %to_s12210
  %t21 = icmp sle i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L623, label %L624  ; WHILE cond -> body/exit
  ; -- loop body (L623)
L623:
  %ss.mark.entry.25 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.25, ptr %ss.mark.24
  ; [sparrow-templates.adb:343:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.27 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.27, ptr %ss.mark.26
  ; [sparrow-templates.adb:344:13]
  ; CONST Item : ptr
  %t30 = getelementptr i8, ptr %this_s12208, i64 16  ; field
  %t31 = load {ptr, ptr}, ptr %t30  ; .Operations
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %a.bounds = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = icmp eq ptr %a.data.32, null
  br i1 %t38, label %L625, label %L626, !prof !0
L625:
  br label %L621  ; access check (null dereference)
L626:
  %t39 = load i32, ptr %index_s12219
  %a.last = sext i32 %t39 to i64
  %t41 = sext i32 %a1.first to i64
  %t42 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t41  ; index - first
  %t44 = sub i64 %t42, %t41
  %t45 = add i64 %t44, 1
  %t46 = icmp slt i64 %t45, 1
  %index.room = select i1 %t46, i64 0, i64 %t45  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L627, label %L628, !prof !0
L627:
  br label %L621  ; index check failed
L628:
  %t49 = sext i32 %t39 to i64
  %t50 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t49, %t50  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [13 x i8], ptr %a.data.32, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12220, ptr %a.elt.addr, i64 13, i1 false)
  ; [sparrow-templates.adb:346:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t55 = getelementptr i8, ptr %item_s12220, i64 0  ; field
  %t56 = load i8, ptr %t55  ; .Kind
  ; -- dispatch 5 alternative(s): 7 switch entry(s), 0 range compare(s)
  switch i8 %t56, label %L629 [ i8 0, label %L630 i8 1, label %L631 i8 2, label %L631 i8 3, label %L632 i8 4, label %L632 i8 5, label %L633 i8 6, label %L634 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L630)
L630:
  ; [sparrow-templates.adb:348:19]
  ; CALL Append
  ; apply Append (procedure)
  ; apply S (symbol)
  %t58 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat = load {ptr, ptr}, ptr %t58
  %a.data.60 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t67 = getelementptr i8, ptr %item_s12220, i64 1  ; field
  %t68 = load i32, ptr %t67  ; .First
  %t70 = getelementptr i8, ptr %item_s12220, i64 5  ; field
  %t71 = load i32, ptr %t70  ; .Last
  %t72 = icmp slt i32 %t68, %a1.first.63
  %t73 = icmp sgt i32 %t68, %a1.last.65
  %t74 = or i1 %t72, %t73
  %t75 = icmp slt i32 %t71, %a1.first.63
  %t76 = or i1 %t74, %t75
  %t77 = icmp sgt i32 %t71, %a1.last.65
  %t78 = or i1 %t76, %t77
  %t79 = icmp sle i32 %t68, %t71
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L635, label %L636, !prof !0
L635:
  br label %L621  ; slice bound outside array
L636:
  %t81 = sub i32 %t68, %a1.first.63
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.60, i32 %t81  ; &A (slice'FIRST)
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t68, ptr %a1.first.addr.84
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t71, ptr %a1.last.addr.85
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12215, {ptr, ptr} %fat.87)
  ; [sparrow-templates.adb:349:19]
  ; ASSIGN Index :=
  %t88 = load i32, ptr %index_s12219
  %t89 = add i32 0, 1
  %t91 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t88, i32 %t89)
  %t92 = extractvalue {i32, i1} %t91, 0
  %t93 = extractvalue {i32, i1} %t91, 1
  br i1 %t93, label %L637, label %L638, !prof !0
L637:
  br label %L621  ; arithmetic overflow
L638:
  %t97 = icmp sge i32 %t92, 0
  %t98 = icmp sle i32 %t92, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L640, label %L639, !prof !1
L639:
  br label %L621  ; bound check
L640:
  store i32 %t92, ptr %index_s12219  ; assignment
  br label %L629
  ; -- alternative #2 body (L631)
L631:
  ; [sparrow-templates.adb:352:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.101 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.101, ptr %ss.mark.100
  ; [sparrow-templates.adb:353:22]
  ; CONST Found : ptr
  ; apply Resolve (function)
  %t104 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.105 = load {ptr, ptr}, ptr %t104
  %t107 = getelementptr i8, ptr %item_s12220, i64 1  ; field
  %t108 = load i32, ptr %t107  ; .First
  %t110 = getelementptr i8, ptr %item_s12220, i64 5  ; field
  %t111 = load i32, ptr %t110  ; .Last
  %t113 = load i32, ptr %depth_s12214
  %t114 = call i104 @sparrow__templates__resolve_s3543819985(ptr %data_s12212, {ptr, ptr} %fat.105, i32 %t108, i32 %t111, ptr %stack_s12213, i32 %t113)
  store i104 %t114, ptr %t115, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12221, ptr %t115, i64 13, i1 false)
  ; [sparrow-templates.adb:354:22]
  ; VAR Value : ptr
  %t117 = getelementptr i8, ptr %value_s12222, i64 0
  call void @llvm.memset.p0.i64(ptr %t117, i8 0, i64 21, i1 false)  ; cleared
  %t118 = getelementptr i8, ptr %value_s12222, i64 0
  %t119 = add i32 0, 0
  %t122 = icmp sge i32 %t119, 0
  %t123 = icmp sle i32 %t119, 2147483647
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L642, label %L641, !prof !1
L641:
  br label %L621  ; bound check
L642:
  %t125 = getelementptr i8, ptr %t118, i64 16  ; Length default
  store i32 %t119, ptr %t125
  %t127 = getelementptr i8, ptr %t118, i64 20  ; Overflowed default
  store i8 0, ptr %t127
  %t128 = getelementptr i8, ptr %t118, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t128  ; access default = null
  ; [sparrow-templates.adb:356:22]
  ; CASE statement
  ; -- evaluate selector expression
  %t130 = getelementptr i8, ptr %found_s12221, i64 0  ; field
  %t131 = load i8, ptr %t130  ; .Kind
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t131, label %L646 [ i8 3, label %L644 i8 2, label %L645 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L644)
L644:
  ; [sparrow-templates.adb:358:28]
  ; IF statement
  ; -- evaluate condition
  %t133 = getelementptr i8, ptr %item_s12220, i64 0  ; field
  %t134 = load i8, ptr %t133  ; .Kind
  %t136 = icmp eq i8 %t134, 2
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L648, label %L649  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L648:
  ; [sparrow-templates.adb:359:31]
  ; CALL Append_Value
  ; apply Append_Value (procedure)
  %t141 = getelementptr i8, ptr %found_s12221, i64 1  ; field
  %t142 = load i32, ptr %t141  ; .Where
  ; apply Str_UTF8 (type conversion)
  ; apply S (symbol)
  %t143 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.144 = load {ptr, ptr}, ptr %t143
  %a.data.145 = extractvalue {ptr, ptr} %fat.144, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %fat.144, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %t152 = getelementptr i8, ptr %found_s12221, i64 5  ; field
  %t153 = load i32, ptr %t152  ; .First
  %t155 = getelementptr i8, ptr %found_s12221, i64 9  ; field
  %t156 = load i32, ptr %t155  ; .Last
  %t157 = icmp slt i32 %t153, %a1.first.148
  %t158 = icmp sgt i32 %t153, %a1.last.150
  %t159 = or i1 %t157, %t158
  %t160 = icmp slt i32 %t156, %a1.first.148
  %t161 = or i1 %t159, %t160
  %t162 = icmp sgt i32 %t156, %a1.last.150
  %t163 = or i1 %t161, %t162
  %t164 = icmp sle i32 %t153, %t156
  %t165 = and i1 %t163, %t164
  br i1 %t165, label %L650, label %L651, !prof !0
L650:
  br label %L621  ; slice bound outside array
L651:
  %t166 = sub i32 %t153, %a1.first.148
  %slice.data.167 = getelementptr inbounds [1 x i8], ptr %a.data.145, i32 %t166  ; &A (slice'FIRST)
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.slot.168, i32 0
  store i32 %t153, ptr %a1.first.addr.169
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.slot.168, i32 1
  store i32 %t156, ptr %a1.last.addr.170
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %slice.data.167, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr %a.bounds.slot.168, 1
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.172, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t180 = icmp sle i32 %a1.first.175, %a1.last.177
  %t181 = icmp slt i32 %a1.first.175, 1
  %t182 = icmp sgt i32 %a1.first.175, 2147483647
  %t183 = or i1 %t181, %t182  ; low bound outside index subtype
  %t184 = icmp slt i32 %a1.last.177, 1
  %t185 = icmp sgt i32 %a1.last.177, 2147483647
  %t186 = or i1 %t184, %t185  ; high bound outside index subtype
  %t187 = or i1 %t183, %t186
  %t188 = and i1 %t180, %t187  ; non-null dim bound outside index subtype
  br i1 %t188, label %L652, label %L653, !prof !0
L652:
  br label %L621  ; array bound outside target index subtype
L653:
  call void @sparrow__templates__append_value_s3560443373(ptr %data_s12212, i32 %t142, {ptr, ptr} %fat.172, ptr %into_s12215)
  br label %L647
L649:
  ; -- ELSE branch
  ; [sparrow-templates.adb:361:31]
  ; CALL Append_Value
  ; apply Append_Value (procedure)
  %t192 = getelementptr i8, ptr %found_s12221, i64 1  ; field
  %t193 = load i32, ptr %t192  ; .Where
  ; apply Str_UTF8 (type conversion)
  ; apply S (symbol)
  %t194 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.195 = load {ptr, ptr}, ptr %t194
  %a.data.196 = extractvalue {ptr, ptr} %fat.195, 0
  %a.bounds.197 = extractvalue {ptr, ptr} %fat.195, 1
  %a1.first.addr.198 = getelementptr inbounds i32, ptr %a.bounds.197, i32 0
  %a1.first.199 = load i32, ptr %a1.first.addr.198
  %a1.last.addr.200 = getelementptr inbounds i32, ptr %a.bounds.197, i32 1
  %a1.last.201 = load i32, ptr %a1.last.addr.200
  %t203 = getelementptr i8, ptr %found_s12221, i64 5  ; field
  %t204 = load i32, ptr %t203  ; .First
  %t206 = getelementptr i8, ptr %found_s12221, i64 9  ; field
  %t207 = load i32, ptr %t206  ; .Last
  %t208 = icmp slt i32 %t204, %a1.first.199
  %t209 = icmp sgt i32 %t204, %a1.last.201
  %t210 = or i1 %t208, %t209
  %t211 = icmp slt i32 %t207, %a1.first.199
  %t212 = or i1 %t210, %t211
  %t213 = icmp sgt i32 %t207, %a1.last.201
  %t214 = or i1 %t212, %t213
  %t215 = icmp sle i32 %t204, %t207
  %t216 = and i1 %t214, %t215
  br i1 %t216, label %L654, label %L655, !prof !0
L654:
  br label %L621  ; slice bound outside array
L655:
  %t217 = sub i32 %t204, %a1.first.199
  %slice.data.218 = getelementptr inbounds [1 x i8], ptr %a.data.196, i32 %t217  ; &A (slice'FIRST)
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 0
  store i32 %t204, ptr %a1.first.addr.220
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 1
  store i32 %t207, ptr %a1.last.addr.221
  %fat.data.222 = insertvalue {ptr, ptr} undef, ptr %slice.data.218, 0
  %fat.223 = insertvalue {ptr, ptr} %fat.data.222, ptr %a.bounds.slot.219, 1
  %a.bounds.224 = extractvalue {ptr, ptr} %fat.223, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %t231 = icmp sle i32 %a1.first.226, %a1.last.228
  %t232 = icmp slt i32 %a1.first.226, 1
  %t233 = icmp sgt i32 %a1.first.226, 2147483647
  %t234 = or i1 %t232, %t233  ; low bound outside index subtype
  %t235 = icmp slt i32 %a1.last.228, 1
  %t236 = icmp sgt i32 %a1.last.228, 2147483647
  %t237 = or i1 %t235, %t236  ; high bound outside index subtype
  %t238 = or i1 %t234, %t237
  %t239 = and i1 %t231, %t238  ; non-null dim bound outside index subtype
  br i1 %t239, label %L656, label %L657, !prof !0
L656:
  br label %L621  ; array bound outside target index subtype
L657:
  call void @sparrow__templates__append_value_s3560443373(ptr %data_s12212, i32 %t193, {ptr, ptr} %fat.223, ptr %value_s12222)
  ; [sparrow-templates.adb:363:31]
  ; CALL Append_Html_Escaped
  ; apply Append_Html_Escaped (procedure)
  ; apply Str_UTF8 (type conversion)
  ; apply Content (function)
  %t243 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %value_s12222)
  %a.bounds.244 = extractvalue {ptr, ptr} %t243, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %t251 = icmp sle i32 %a1.first.246, %a1.last.248
  %t252 = icmp slt i32 %a1.first.246, 1
  %t253 = icmp sgt i32 %a1.first.246, 2147483647
  %t254 = or i1 %t252, %t253  ; low bound outside index subtype
  %t255 = icmp slt i32 %a1.last.248, 1
  %t256 = icmp sgt i32 %a1.last.248, 2147483647
  %t257 = or i1 %t255, %t256  ; high bound outside index subtype
  %t258 = or i1 %t254, %t257
  %t259 = and i1 %t251, %t258  ; non-null dim bound outside index subtype
  br i1 %t259, label %L658, label %L659, !prof !0
L658:
  br label %L621  ; array bound outside target index subtype
L659:
  call void @sparrow__templates__append_html_escaped_s3049062459(ptr %into_s12215, {ptr, ptr} %t243)
  ; [sparrow-templates.adb:364:31]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %value_s12222)
  br label %L647
  ; -- END IF
L647:
  br label %L643
  ; -- alternative #2 body (L645)
L645:
  ; [sparrow-templates.adb:367:28]
  ; CALL Append
  ; apply Append (procedure)
  %t262 = getelementptr [4 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.263 = insertvalue {ptr, ptr} undef, ptr %t262, 0
  %fat.264 = insertvalue {ptr, ptr} %fat.data.263, ptr @.bnd12, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12215, {ptr, ptr} %fat.264)
  br label %L643
  ; -- alternative #3 body (L646)
L646:
  br label %L643
  ; -- END CASE (L643)
L643:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.100
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-templates.adb:372:19]
  ; ASSIGN Index :=
  %t266 = load i32, ptr %index_s12219
  %t267 = add i32 0, 1
  %t269 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t266, i32 %t267)
  %t270 = extractvalue {i32, i1} %t269, 0
  %t271 = extractvalue {i32, i1} %t269, 1
  br i1 %t271, label %L660, label %L661, !prof !0
L660:
  br label %L621  ; arithmetic overflow
L661:
  %t275 = icmp sge i32 %t270, 0
  %t276 = icmp sle i32 %t270, 2147483647
  %t277 = and i1 %t275, %t276
  br i1 %t277, label %L663, label %L662, !prof !1
L662:
  br label %L621  ; bound check
L663:
  store i32 %t270, ptr %index_s12219  ; assignment
  br label %L629
  ; -- alternative #3 body (L632)
L632:
  ; [sparrow-templates.adb:375:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:376:22]
  ; CONST Found : ptr
  ; apply Resolve (function)
  %t280 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.281 = load {ptr, ptr}, ptr %t280
  %t283 = getelementptr i8, ptr %item_s12220, i64 1  ; field
  %t284 = load i32, ptr %t283  ; .First
  %t286 = getelementptr i8, ptr %item_s12220, i64 5  ; field
  %t287 = load i32, ptr %t286  ; .Last
  %t289 = load i32, ptr %depth_s12214
  %t290 = call i104 @sparrow__templates__resolve_s3543819985(ptr %data_s12212, {ptr, ptr} %fat.281, i32 %t284, i32 %t287, ptr %stack_s12213, i32 %t289)
  store i104 %t290, ptr %t291, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12223, ptr %t291, i64 13, i1 false)
  ; [sparrow-templates.adb:377:22]
  ; CONST Name : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  ; apply S (symbol)
  %t293 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.294 = load {ptr, ptr}, ptr %t293
  %a.data.295 = extractvalue {ptr, ptr} %fat.294, 0
  %a.bounds.296 = extractvalue {ptr, ptr} %fat.294, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %t302 = getelementptr i8, ptr %found_s12223, i64 5  ; field
  %t303 = load i32, ptr %t302  ; .First
  %t305 = getelementptr i8, ptr %found_s12223, i64 9  ; field
  %t306 = load i32, ptr %t305  ; .Last
  %t307 = icmp slt i32 %t303, %a1.first.298
  %t308 = icmp sgt i32 %t303, %a1.last.300
  %t309 = or i1 %t307, %t308
  %t310 = icmp slt i32 %t306, %a1.first.298
  %t311 = or i1 %t309, %t310
  %t312 = icmp sgt i32 %t306, %a1.last.300
  %t313 = or i1 %t311, %t312
  %t314 = icmp sle i32 %t303, %t306
  %t315 = and i1 %t313, %t314
  br i1 %t315, label %L664, label %L665, !prof !0
L664:
  br label %L621  ; slice bound outside array
L665:
  %t316 = sub i32 %t303, %a1.first.298
  %slice.data.317 = getelementptr inbounds [1 x i8], ptr %a.data.295, i32 %t316  ; &A (slice'FIRST)
  %a1.first.addr.319 = getelementptr inbounds i32, ptr %a.bounds.slot.318, i32 0
  store i32 %t303, ptr %a1.first.addr.319
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.slot.318, i32 1
  store i32 %t306, ptr %a1.last.addr.320
  %fat.data.321 = insertvalue {ptr, ptr} undef, ptr %slice.data.317, 0
  %fat.322 = insertvalue {ptr, ptr} %fat.data.321, ptr %a.bounds.slot.318, 1
  %a.bounds.323 = extractvalue {ptr, ptr} %fat.322, 1
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.323, i32 0
  %a1.first.325 = load i32, ptr %a1.first.addr.324
  %a1.last.addr.326 = getelementptr inbounds i32, ptr %a.bounds.323, i32 1
  %a1.last.327 = load i32, ptr %a1.last.addr.326
  %t330 = icmp sle i32 %a1.first.325, %a1.last.327
  %t331 = icmp slt i32 %a1.first.325, 1
  %t332 = icmp sgt i32 %a1.first.325, 2147483647
  %t333 = or i1 %t331, %t332  ; low bound outside index subtype
  %t334 = icmp slt i32 %a1.last.327, 1
  %t335 = icmp sgt i32 %a1.last.327, 2147483647
  %t336 = or i1 %t334, %t335  ; high bound outside index subtype
  %t337 = or i1 %t333, %t336
  %t338 = and i1 %t330, %t337  ; non-null dim bound outside index subtype
  br i1 %t338, label %L666, label %L667, !prof !0
L666:
  br label %L621  ; array bound outside target index subtype
L667:
  %a.data.339 = extractvalue {ptr, ptr} %fat.322, 0
  %a.bounds.340 = extractvalue {ptr, ptr} %fat.322, 1
  %a1.first.addr.341 = getelementptr inbounds i32, ptr %a.bounds.340, i32 0
  %a1.first.342 = load i32, ptr %a1.first.addr.341
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.340, i32 1
  %a1.last.344 = load i32, ptr %a1.last.addr.343
  %t345 = sext i32 %a1.first.342 to i64
  %t346 = sext i32 %a1.last.344 to i64
  %t347 = sub i64 %t346, %t345
  %t348 = add i64 %t347, 1
  %t349 = icmp sgt i64 %t345, %t346
  %t350 = select i1 %t349, i64 0, i64 %t348
  %stack.now.351 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.352 = ptrtoint ptr %stack.now.351 to i64
  %frame.reaches = sub i64 %stack.now.addr.352, %t350  ; where this frame reaches
  %stack.floor.354 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.355 = icmp ugt i64 %frame.reaches, %stack.floor.354
  br i1 %stack.fits.355, label %L669, label %L668, !prof !1  ; stack extent probe
L668:
  call void @__ada_stack_check(i64 %t350)  ; storage exhaustion check
  br label %L669
L669:
  %t356 = alloca i8, i64 %t350, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t356)
  call void @llvm.memcpy.p0.p0.i64(ptr %t356, ptr %a.data.339, i64 %t350, i1 false)
  %a1.first.addr.358 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 0
  store i32 %a1.first.342, ptr %a1.first.addr.358
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 1
  store i32 %a1.last.344, ptr %a1.last.addr.359
  %fat.data.360 = insertvalue {ptr, ptr} undef, ptr %t356, 0
  %fat.361 = insertvalue {ptr, ptr} %fat.data.360, ptr %a.bounds.slot.357, 1
  store {ptr, ptr} %fat.361, ptr %name_s12224
  ; [sparrow-templates.adb:378:22]
  ; CONST Count : i32
  ; [sparrow-templates.adb:379:25]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t363 = getelementptr i8, ptr %found_s12223, i64 0  ; field
  %t364 = load i8, ptr %t363  ; .Kind
  store i1 true, ptr %t365
  %t367 = icmp eq i8 %t364, 4
  %t368 = xor i1 %t367, 1
  %t369 = load i1, ptr %t365
  %t370 = and i1 %t369, %t368
  store i1 %t370, ptr %t365
  %t371 = load i1, ptr %t365
  br i1 %t371, label %L672, label %L671  ; try the next choice while none has matched
L672:
  %t373 = icmp eq i8 %t364, 5
  %t374 = xor i1 %t373, 1
  %t375 = load i1, ptr %t365
  %t376 = and i1 %t375, %t374
  store i1 %t376, ptr %t365
  br label %L671
L671:
  %t377 = load i1, ptr %t365
  %t378 = xor i1 %t377, 1
  %t379 = zext i1 %t378 to i8
  %t380 = icmp ne i8 %t379, 0
  br i1 %t380, label %L673, label %L674  ; IF expression condition
L673:
  ; apply Item_Count (function)
  %t383 = getelementptr i8, ptr %found_s12223, i64 1  ; field
  %t384 = load i32, ptr %t383  ; .Where
  %t385 = load {ptr, ptr}, ptr %name_s12224
  %t386 = call i32 @sparrow__templates__item_count_s2814121982(ptr %data_s12212, i32 %t384, {ptr, ptr} %t385)
  br label %L675
L675:
  br label %L670
L674:
  %t387 = add i32 0, 0
  br label %L676
L676:
  br label %L670
L670:
  %t388 = phi i32 [ %t386, %L675 ], [ %t387, %L676 ]
  store i32 %t388, ptr %count_s12225
  ; [sparrow-templates.adb:380:22]
  ; CONST Empty : i8
  %t390 = getelementptr i8, ptr %found_s12223, i64 0  ; field
  %t391 = load i8, ptr %t390  ; .Kind
  store i1 true, ptr %t392
  %t394 = icmp eq i8 %t391, 0
  %t395 = xor i1 %t394, 1
  %t396 = load i1, ptr %t392
  %t397 = and i1 %t396, %t395
  store i1 %t397, ptr %t392
  %t398 = load i1, ptr %t392
  br i1 %t398, label %L678, label %L677  ; try the next choice while none has matched
L678:
  %t400 = icmp eq i8 %t391, 1
  %t401 = xor i1 %t400, 1
  %t402 = load i1, ptr %t392
  %t403 = and i1 %t402, %t401
  store i1 %t403, ptr %t392
  br label %L677
L677:
  %t404 = load i1, ptr %t392
  %t405 = xor i1 %t404, 1
  %t406 = zext i1 %t405 to i8
  %t407 = icmp ne i8 %t406, 0
  br label %Lorelse_check681
Lorelse_check681:
  br i1 %t407, label %Lorelse_done680, label %Lorelse_right679
Lorelse_right679:
  %t409 = getelementptr i8, ptr %found_s12223, i64 0  ; field
  %t410 = load i8, ptr %t409  ; .Kind
  %t412 = icmp eq i8 %t410, 4
  %t413 = zext i1 %t412 to i8
  %t414 = icmp ne i8 %t413, 0
  br label %Landthen_check684
Landthen_check684:
  br i1 %t414, label %Landthen_right682, label %Landthen_done683
Landthen_right682:
  %t415 = load i32, ptr %count_s12225
  %t416 = add i32 0, 0
  %t417 = icmp eq i32 %t415, %t416
  %t418 = zext i1 %t417 to i8
  %t419 = icmp ne i8 %t418, 0
  br label %Landthen_merge685
Landthen_merge685:
  br label %Landthen_done683
Landthen_done683:
  %t420 = phi i1 [ false, %Landthen_check684 ], [ %t419, %Landthen_merge685 ]
  %t421 = zext i1 %t420 to i8
  %t422 = icmp ne i8 %t421, 0
  br label %Lorelse_merge686
Lorelse_merge686:
  br label %Lorelse_done680
Lorelse_done680:
  %t423 = phi i1 [ true, %Lorelse_check681 ], [ %t422, %Lorelse_merge686 ]
  %t424 = zext i1 %t423 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t424, ptr %empty_s12226
  ; [sparrow-templates.adb:383:22]
  ; IF statement
  ; -- evaluate condition
  %t426 = getelementptr i8, ptr %item_s12220, i64 0  ; field
  %t427 = load i8, ptr %t426  ; .Kind
  %t429 = icmp eq i8 %t427, 4
  %t430 = zext i1 %t429 to i8
  %t431 = icmp ne i8 %t430, 0
  br i1 %t431, label %L688, label %L689  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L688:
  ; [sparrow-templates.adb:384:25]
  ; IF statement
  ; -- evaluate condition
  %t432 = load i8, ptr %empty_s12226, !range !8
  %t433 = icmp ne i8 %t432, 0
  br i1 %t433, label %L691, label %L692  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L691:
  ; [sparrow-templates.adb:385:28]
  ; CALL Render_Range
  ; apply Render_Range (procedure)
  %t435 = load i32, ptr %index_s12219
  %t436 = add i32 0, 1
  %t438 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t435, i32 %t436)
  %t439 = extractvalue {i32, i1} %t438, 0
  %t440 = extractvalue {i32, i1} %t438, 1
  br i1 %t440, label %L693, label %L694, !prof !0
L693:
  br label %L621  ; arithmetic overflow
L694:
  %t442 = getelementptr i8, ptr %item_s12220, i64 9  ; field
  %t443 = load i32, ptr %t442  ; .Partner
  %t444 = add i32 0, 1
  %t446 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t443, i32 %t444)
  %t447 = extractvalue {i32, i1} %t446, 0
  %t448 = extractvalue {i32, i1} %t446, 1
  br i1 %t448, label %L695, label %L696, !prof !0
L695:
  br label %L621  ; arithmetic overflow
L696:
  %t449 = load ptr, ptr %partials_s12211
  %t452 = load i32, ptr %depth_s12214
  %t454 = load i32, ptr %nesting_s12216
  call void @sparrow__templates__render_range_s3932101485(ptr %this_s12208, i32 %t439, i32 %t447, ptr %t449, ptr %data_s12212, ptr %stack_s12213, i32 %t452, ptr %into_s12215, i32 %t454)
  br label %L690
L692:
  br label %L690
  ; -- END IF
L690:
  br label %L687

  ; -- ELSIF #1
  ; [sparrow-templates.adb:388:22]
L689:
  %t455 = load i8, ptr %empty_s12226, !range !8
  %t457 = icmp ne i8 %t455, 0
  %t458 = xor i1 %t457, 1
  %t456 = zext i1 %t458 to i8
  %t459 = icmp ne i8 %t456, 0
  br i1 %t459, label %L697, label %L698  ; ELSIF cond
L697:
  ; [sparrow-templates.adb:389:25]
  ; IF statement
  ; -- evaluate condition
  %t461 = getelementptr i8, ptr %found_s12223, i64 0  ; field
  %t462 = load i8, ptr %t461  ; .Kind
  store i1 true, ptr %t463
  %t465 = icmp eq i8 %t462, 4
  %t466 = xor i1 %t465, 1
  %t467 = load i1, ptr %t463
  %t468 = and i1 %t467, %t466
  store i1 %t468, ptr %t463
  %t469 = load i1, ptr %t463
  br i1 %t469, label %L701, label %L700  ; try the next choice while none has matched
L701:
  %t471 = icmp eq i8 %t462, 5
  %t472 = xor i1 %t471, 1
  %t473 = load i1, ptr %t463
  %t474 = and i1 %t473, %t472
  store i1 %t474, ptr %t463
  br label %L700
L700:
  %t475 = load i1, ptr %t463
  %t476 = xor i1 %t475, 1
  %t477 = zext i1 %t476 to i8
  %t478 = icmp ne i8 %t477, 0
  br label %Landthen_check704
Landthen_check704:
  br i1 %t478, label %Landthen_right702, label %Landthen_done703
Landthen_right702:
  %t479 = load i32, ptr %depth_s12214
  %t480 = add i32 0, 256  ; Last'LAST(1)
  %t481 = icmp slt i32 %t479, %t480
  %t482 = zext i1 %t481 to i8
  %t483 = icmp ne i8 %t482, 0
  br label %Landthen_merge705
Landthen_merge705:
  br label %Landthen_done703
Landthen_done703:
  %t484 = phi i1 [ false, %Landthen_check704 ], [ %t483, %Landthen_merge705 ]
  %t485 = zext i1 %t484 to i8
  %t486 = icmp ne i8 %t485, 0
  br i1 %t486, label %L706, label %L707  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L706:
  ; [sparrow-templates.adb:390:28]
  ; FOR Number IN  ... LOOP
  ; -- storage for loop parameter Number
  ; -- compute range bounds
  %t487 = add i32 0, 1
  %t488 = load i32, ptr %count_s12225
  ; -- loop.entry: no iteration at all if the range is null
  %Number.range.null = icmp sgt i32 %t487, %t488
  br i1 %Number.range.null, label %L711, label %L708, !prof !5  ; -> loop.exit / loop.init
L708:
  store i32 %t487, ptr %number_s12227
  %iteration.mark.490 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L709
L709:
  %t491 = load i32, ptr %number_s12227
  ; [sparrow-templates.adb:391:31]
  ; ASSIGN indexed/slice :=
  %t493 = load i32, ptr %depth_s12214
  %t494 = add i32 0, 1
  %t496 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t493, i32 %t494)
  %t497 = extractvalue {i32, i1} %t496, 0
  %t498 = extractvalue {i32, i1} %t496, 1
  br i1 %t498, label %L712, label %L713, !prof !0
L712:
  br label %L621  ; arithmetic overflow
L713:
  %index.below.first = icmp slt i32 %t497, 1
  %index.above.last = icmp sgt i32 %t497, 256
  %t501 = or i1 %index.below.first, %index.above.last
  br i1 %t501, label %L714, label %L715, !prof !0
L714:
  br label %L621  ; index check failed
L715:
  %t502 = zext i32 %t497 to i64
  %elt.offset.503 = sub nsw i64 %t502, 1  ; index - A'FIRST
  %a.elt.addr.504 = getelementptr inbounds i32, ptr %stack_s12213, i64 %elt.offset.503  ; &A (I)
  ; apply Item (function)
  %t507 = getelementptr i8, ptr %found_s12223, i64 1  ; field
  %t508 = load i32, ptr %t507  ; .Where
  %t509 = load {ptr, ptr}, ptr %name_s12224
  %t510 = load i32, ptr %number_s12227
  %t513 = icmp sge i32 %t510, 1
  %t514 = icmp sle i32 %t510, 2147483647
  %t515 = and i1 %t513, %t514
  br i1 %t515, label %L717, label %L716, !prof !1
L716:
  br label %L621  ; bound check
L717:
  %t516 = call i32 @sparrow__templates__item_s3723910168(ptr %data_s12212, i32 %t508, {ptr, ptr} %t509, i32 %t510)
  ; bound check omitted: the operands confine the value to Scope
  store i32 %t516, ptr %a.elt.addr.504  ; assignment
  ; [sparrow-templates.adb:392:31]
  ; CALL Render_Range
  ; apply Render_Range (procedure)
  %t518 = load i32, ptr %index_s12219
  %t519 = add i32 0, 1
  %t521 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t518, i32 %t519)
  %t522 = extractvalue {i32, i1} %t521, 0
  %t523 = extractvalue {i32, i1} %t521, 1
  br i1 %t523, label %L718, label %L719, !prof !0
L718:
  br label %L621  ; arithmetic overflow
L719:
  %t525 = getelementptr i8, ptr %item_s12220, i64 9  ; field
  %t526 = load i32, ptr %t525  ; .Partner
  %t527 = add i32 0, 1
  %t529 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t526, i32 %t527)
  %t530 = extractvalue {i32, i1} %t529, 0
  %t531 = extractvalue {i32, i1} %t529, 1
  br i1 %t531, label %L720, label %L721, !prof !0
L720:
  br label %L621  ; arithmetic overflow
L721:
  %t532 = load ptr, ptr %partials_s12211
  %t535 = load i32, ptr %depth_s12214
  %t536 = add i32 0, 1
  %t538 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t535, i32 %t536)
  %t539 = extractvalue {i32, i1} %t538, 0
  %t540 = extractvalue {i32, i1} %t538, 1
  br i1 %t540, label %L722, label %L723, !prof !0
L722:
  br label %L621  ; arithmetic overflow
L723:
  %t542 = load i32, ptr %nesting_s12216
  call void @sparrow__templates__render_range_s3932101485(ptr %this_s12208, i32 %t522, i32 %t530, ptr %t532, ptr %data_s12212, ptr %stack_s12213, i32 %t539, ptr %into_s12215, i32 %t542)
  br label %L710
L710:
  %Number.at.last = icmp eq i32 %t491, %t488
  br i1 %Number.at.last, label %L711, label %L724  ; -> loop.exit / loop.inc
L724:
  %t544 = add nsw i32 %t491, 1
  store i32 %t544, ptr %number_s12227
  br label %L709
L711:
  br label %L699

  ; -- ELSIF #1
  ; [sparrow-templates.adb:395:25]
L707:
  %t546 = getelementptr i8, ptr %found_s12223, i64 0  ; field
  %t547 = load i8, ptr %t546  ; .Kind
  store i1 true, ptr %t548
  %t550 = icmp eq i8 %t547, 2
  %t551 = xor i1 %t550, 1
  %t552 = load i1, ptr %t548
  %t553 = and i1 %t552, %t551
  store i1 %t553, ptr %t548
  %t554 = load i1, ptr %t548
  br i1 %t554, label %L726, label %L725  ; try the next choice while none has matched
L726:
  %t556 = icmp eq i8 %t547, 3
  %t557 = xor i1 %t556, 1
  %t558 = load i1, ptr %t548
  %t559 = and i1 %t558, %t557
  store i1 %t559, ptr %t548
  br label %L725
L725:
  %t560 = load i1, ptr %t548
  %t561 = xor i1 %t560, 1
  %t562 = zext i1 %t561 to i8
  %t563 = icmp ne i8 %t562, 0
  br i1 %t563, label %L727, label %L728  ; ELSIF cond
L727:
  ; [sparrow-templates.adb:396:28]
  ; CALL Render_Range
  ; apply Render_Range (procedure)
  %t565 = load i32, ptr %index_s12219
  %t566 = add i32 0, 1
  %t568 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t565, i32 %t566)
  %t569 = extractvalue {i32, i1} %t568, 0
  %t570 = extractvalue {i32, i1} %t568, 1
  br i1 %t570, label %L729, label %L730, !prof !0
L729:
  br label %L621  ; arithmetic overflow
L730:
  %t572 = getelementptr i8, ptr %item_s12220, i64 9  ; field
  %t573 = load i32, ptr %t572  ; .Partner
  %t574 = add i32 0, 1
  %t576 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t573, i32 %t574)
  %t577 = extractvalue {i32, i1} %t576, 0
  %t578 = extractvalue {i32, i1} %t576, 1
  br i1 %t578, label %L731, label %L732, !prof !0
L731:
  br label %L621  ; arithmetic overflow
L732:
  %t579 = load ptr, ptr %partials_s12211
  %t582 = load i32, ptr %depth_s12214
  %t584 = load i32, ptr %nesting_s12216
  call void @sparrow__templates__render_range_s3932101485(ptr %this_s12208, i32 %t569, i32 %t577, ptr %t579, ptr %data_s12212, ptr %stack_s12213, i32 %t582, ptr %into_s12215, i32 %t584)
  br label %L699
L728:
  br label %L699
  ; -- END IF
L699:
  br label %L687
L698:
  br label %L687
  ; -- END IF
L687:
  ; [sparrow-templates.adb:401:19]
  ; ASSIGN Index :=
  %t586 = getelementptr i8, ptr %item_s12220, i64 9  ; field
  %t587 = load i32, ptr %t586  ; .Partner
  %t588 = add i32 0, 1
  %t590 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t587, i32 %t588)
  %t591 = extractvalue {i32, i1} %t590, 0
  %t592 = extractvalue {i32, i1} %t590, 1
  br i1 %t592, label %L733, label %L734, !prof !0
L733:
  br label %L621  ; arithmetic overflow
L734:
  %t596 = icmp sge i32 %t591, 0
  %t597 = icmp sle i32 %t591, 2147483647
  %t598 = and i1 %t596, %t597
  br i1 %t598, label %L736, label %L735, !prof !1
L735:
  br label %L621  ; bound check
L736:
  store i32 %t591, ptr %index_s12219  ; assignment
  br label %L629
  ; -- alternative #4 body (L633)
L633:
  ; [sparrow-templates.adb:404:19]
  ; ASSIGN Index :=
  %t599 = load i32, ptr %index_s12219
  %t600 = add i32 0, 1
  %t602 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t599, i32 %t600)
  %t603 = extractvalue {i32, i1} %t602, 0
  %t604 = extractvalue {i32, i1} %t602, 1
  br i1 %t604, label %L737, label %L738, !prof !0
L737:
  br label %L621  ; arithmetic overflow
L738:
  %t608 = icmp sge i32 %t603, 0
  %t609 = icmp sle i32 %t603, 2147483647
  %t610 = and i1 %t608, %t609
  br i1 %t610, label %L740, label %L739, !prof !1
L739:
  br label %L621  ; bound check
L740:
  store i32 %t603, ptr %index_s12219  ; assignment
  br label %L629
  ; -- alternative #5 body (L634)
L634:
  ; [sparrow-templates.adb:407:19]
  ; IF statement
  ; -- evaluate condition
  %t611 = load ptr, ptr %partials_s12211
  %t612 = inttoptr i64 0 to ptr
  %t613 = icmp ne ptr %t611, %t612
  %t614 = zext i1 %t613 to i8
  %t615 = icmp ne i8 %t614, 0
  br label %Landthen_check744
Landthen_check744:
  br i1 %t615, label %Landthen_right742, label %Landthen_done743
Landthen_right742:
  %t616 = load i32, ptr %nesting_s12216
  %t618 = icmp slt i32 %t616, 32
  %t619 = zext i1 %t618 to i8
  %t620 = icmp ne i8 %t619, 0
  br label %Landthen_merge745
Landthen_merge745:
  br label %Landthen_done743
Landthen_done743:
  %t621 = phi i1 [ false, %Landthen_check744 ], [ %t620, %Landthen_merge745 ]
  %t622 = zext i1 %t621 to i8
  %t623 = icmp ne i8 %t622, 0
  br i1 %t623, label %L746, label %L747  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L746:
  ; [sparrow-templates.adb:408:22]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:409:25]
  ; CONST Included : ptr
  ; apply Find (function)
  %t624 = load ptr, ptr %partials_s12211
  %t626 = icmp eq ptr %t624, null
  br i1 %t626, label %L748, label %L749, !prof !0
L748:
  br label %L621  ; access check (null dereference)
L749:
  ; apply S (symbol)
  %t627 = load ptr, ptr %s__renamed_addr_s12217  ; renamed address
  %fat.628 = load {ptr, ptr}, ptr %t627
  %a.data.629 = extractvalue {ptr, ptr} %fat.628, 0
  %a.bounds.630 = extractvalue {ptr, ptr} %fat.628, 1
  %a1.first.addr.631 = getelementptr inbounds i32, ptr %a.bounds.630, i32 0
  %a1.first.632 = load i32, ptr %a1.first.addr.631
  %a1.last.addr.633 = getelementptr inbounds i32, ptr %a.bounds.630, i32 1
  %a1.last.634 = load i32, ptr %a1.last.addr.633
  %t636 = getelementptr i8, ptr %item_s12220, i64 1  ; field
  %t637 = load i32, ptr %t636  ; .First
  %t639 = getelementptr i8, ptr %item_s12220, i64 5  ; field
  %t640 = load i32, ptr %t639  ; .Last
  %t641 = icmp slt i32 %t637, %a1.first.632
  %t642 = icmp sgt i32 %t637, %a1.last.634
  %t643 = or i1 %t641, %t642
  %t644 = icmp slt i32 %t640, %a1.first.632
  %t645 = or i1 %t643, %t644
  %t646 = icmp sgt i32 %t640, %a1.last.634
  %t647 = or i1 %t645, %t646
  %t648 = icmp sle i32 %t637, %t640
  %t649 = and i1 %t647, %t648
  br i1 %t649, label %L750, label %L751, !prof !0
L750:
  br label %L621  ; slice bound outside array
L751:
  %t650 = sub i32 %t637, %a1.first.632
  %slice.data.651 = getelementptr inbounds [1 x i8], ptr %a.data.629, i32 %t650  ; &A (slice'FIRST)
  %a1.first.addr.653 = getelementptr inbounds i32, ptr %a.bounds.slot.652, i32 0
  store i32 %t637, ptr %a1.first.addr.653
  %a1.last.addr.654 = getelementptr inbounds i32, ptr %a.bounds.slot.652, i32 1
  store i32 %t640, ptr %a1.last.addr.654
  %fat.data.655 = insertvalue {ptr, ptr} undef, ptr %slice.data.651, 0
  %fat.656 = insertvalue {ptr, ptr} %fat.data.655, ptr %a.bounds.slot.652, 1
  %t657 = call ptr @sparrow__templates__find_s2478724661(ptr %t624, {ptr, ptr} %fat.656)
  store ptr %t657, ptr %included_s12228
  ; [sparrow-templates.adb:411:25]
  ; IF statement
  ; -- evaluate condition
  %t658 = load ptr, ptr %included_s12228
  %t659 = inttoptr i64 0 to ptr
  %t660 = icmp ne ptr %t658, %t659
  %t661 = zext i1 %t660 to i8
  %t662 = icmp ne i8 %t661, 0
  br i1 %t662, label %L753, label %L754  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L753:
  ; [sparrow-templates.adb:412:28]
  ; CALL Render_Template
  ; apply Render_Template (procedure)
  %t663 = load ptr, ptr %included_s12228
  %t665 = icmp eq ptr %t663, null
  br i1 %t665, label %L755, label %L756, !prof !0
L755:
  br label %L621  ; access check (null dereference)
L756:
  %t666 = load ptr, ptr %partials_s12211
  %t669 = load i32, ptr %depth_s12214
  %t671 = load i32, ptr %nesting_s12216
  %t672 = add i32 0, 1
  %t674 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t671, i32 %t672)
  %t675 = extractvalue {i32, i1} %t674, 0
  %t676 = extractvalue {i32, i1} %t674, 1
  br i1 %t676, label %L757, label %L758, !prof !0
L757:
  br label %L621  ; arithmetic overflow
L758:
  call void @sparrow__templates__render_template_s3253692187(ptr %t663, ptr %t666, ptr %data_s12212, ptr %stack_s12213, i32 %t669, ptr %into_s12215, i32 %t675)
  br label %L752
L754:
  br label %L752
  ; -- END IF
L752:
  br label %L741
L747:
  br label %L741
  ; -- END IF
L741:
  ; [sparrow-templates.adb:416:19]
  ; ASSIGN Index :=
  %t677 = load i32, ptr %index_s12219
  %t678 = add i32 0, 1
  %t680 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t677, i32 %t678)
  %t681 = extractvalue {i32, i1} %t680, 0
  %t682 = extractvalue {i32, i1} %t680, 1
  br i1 %t682, label %L759, label %L760, !prof !0
L759:
  br label %L621  ; arithmetic overflow
L760:
  %t686 = icmp sge i32 %t681, 0
  %t687 = icmp sle i32 %t681, 2147483647
  %t688 = and i1 %t686, %t687
  br i1 %t688, label %L762, label %L761, !prof !1
L761:
  br label %L621  ; bound check
L762:
  store i32 %t681, ptr %index_s12219  ; assignment
  br label %L629
  ; -- END CASE (L629)
L629:
  %ss.mark.held.689 = load { ptr, i64, i64 }, ptr %ss.mark.26
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.689)  ; secondary stack master left
  %ss.mark.held.690 = load { ptr, i64, i64 }, ptr %ss.mark.24
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.690)  ; secondary stack master left
  %ss.mark.held.691 = load { ptr, i64, i64 }, ptr %ss.mark.17
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.691)  ; secondary stack reclaimed
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L622
  ; -- END LOOP (L624)
L624:
  %ss.mark.held.692 = load { ptr, i64, i64 }, ptr %ss.mark.17
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.692)  ; secondary stack master left
  %ss.mark.held.693 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.693)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Render_Template
  ; [sparrow-templates.adb:422:4]
; ============================================================
define void @sparrow__templates__render_template_s3253692187(ptr nonnull readonly nocapture dereferenceable(40) %p0, ptr %p1, ptr nonnull readonly dereferenceable(76) %p2, ptr nonnull noalias nocapture dereferenceable(1024) %p3, i32 %p4, ptr nonnull noalias dereferenceable(21) %p5, i32 %p6) {
entry:
  %partials_s12230 = alloca ptr
  %depth_s12233 = alloca i32
  %nesting_s12235 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L764, label %L763, !prof !1  ; stack extent probe
L763:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L764
L764:
  %this_s12229 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store ptr %p1, ptr %partials_s12230
  %data_s12231 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %stack_s12232 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i32 %p4, ptr %depth_s12233
  %into_s12234 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  store i32 %p6, ptr %nesting_s12235
  ; [sparrow-templates.adb:431:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12229, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %t6  ; .Source
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp ne ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check768
Landthen_check768:
  br i1 %t12, label %Landthen_right766, label %Landthen_done767
Landthen_right766:
  %t14 = getelementptr i8, ptr %this_s12229, i64 36  ; field
  %t15 = load i32, ptr %t14  ; .Error_At
  %t16 = add i32 0, 0
  %t17 = icmp eq i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge769
Landthen_merge769:
  br label %Landthen_done767
Landthen_done767:
  %t20 = phi i1 [ false, %Landthen_check768 ], [ %t19, %Landthen_merge769 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check772
Landthen_check772:
  br i1 %t22, label %Landthen_right770, label %Landthen_done771
Landthen_right770:
  %t24 = getelementptr i8, ptr %this_s12229, i64 32  ; field
  %t25 = load i32, ptr %t24  ; .Operation_Total
  %t26 = add i32 0, 0
  %t27 = icmp sgt i32 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Landthen_merge773
Landthen_merge773:
  br label %Landthen_done771
Landthen_done771:
  %t30 = phi i1 [ false, %Landthen_check772 ], [ %t29, %Landthen_merge773 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L774, label %L775  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L774:
  ; [sparrow-templates.adb:432:10]
  ; CALL Render_Range
  ; apply Render_Range (procedure)
  %t34 = add i32 0, 1
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L777, label %L776, !prof !1
L776:
  br label %L778
L778:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; bound check
  unreachable
L777:
  %t42 = getelementptr i8, ptr %this_s12229, i64 32  ; field
  %t43 = load i32, ptr %t42  ; .Operation_Total
  %t44 = load ptr, ptr %partials_s12230
  %t47 = load i32, ptr %depth_s12233
  %t49 = load i32, ptr %nesting_s12235
  call void @sparrow__templates__render_range_s3932101485(ptr %this_s12229, i32 %t34, i32 %t43, ptr %t44, ptr %data_s12231, ptr %stack_s12232, i32 %t47, ptr %into_s12234, i32 %t49)
  br label %L765
L775:
  br label %L765
  ; -- END IF
L765:
  ret void
}


; ============================================================
; PROCEDURE Render
  ; [sparrow-templates.adb:436:4]
; ============================================================
define void @sparrow__templates__render_s3301559149(ptr nonnull readonly nocapture dereferenceable(40) %p0, ptr nonnull readonly dereferenceable(76) %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %stack_s12239 = alloca [256 x i32]
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L780, label %L779, !prof !1  ; stack extent probe
L779:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L780
L780:
  %this_s12236 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %data_s12237 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %into_s12238 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-templates.adb:437:7]
  ; VAR Stack : ptr
  %t7 = getelementptr i8, ptr %data_s12237, i64 8  ; field
  %t8 = load i32, ptr %t7  ; .Top
  %t9 = getelementptr i32, ptr %stack_s12239, i32 0
  store i32 %t8, ptr %t9
  %agg.fill.addr = getelementptr inbounds i32, ptr %stack_s12239, i64 1  ; &aggregate component 1
  call void @llvm.memset.p0.i64(ptr %agg.fill.addr, i8 0, i64 1020, i1 false)  ; aggregate components 1 .. 255
  ; [sparrow-templates.adb:439:7]
  ; CALL Render_Template
  ; apply Render_Template (procedure)
  %t12 = inttoptr i64 0 to ptr
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L782, label %L781, !prof !1
L781:
  br label %L783
L783:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L782:
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L785, label %L784, !prof !1
L784:
  br label %L783  ; bound check
L785:
  call void @sparrow__templates__render_template_s3253692187(ptr %this_s12236, ptr %t12, ptr %data_s12237, ptr %stack_s12239, i32 %t15, ptr %into_s12238, i32 %t23)
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-templates.adb:445:4]
; ============================================================
define void @sparrow__templates__add_s4285930691(ptr nonnull noalias dereferenceable(20) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %name_s12241 = alloca {ptr, ptr}
  %source_s12242 = alloca {ptr, ptr}
  %item_s12244 = alloca ptr, align 8
  %t28 = alloca i8  ; copy-in/copy-out temp
  %index_s12245 = alloca i32  ; loop parameter
  %t129 = alloca i1  ; whether the elements agree
  %larger_s12246 = alloca {ptr, ptr}
  %t439 = alloca [24 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L787, label %L786, !prof !1  ; stack extent probe
L786:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L787
L787:
  %this_s12240 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12241
  store {ptr, ptr} %p2, ptr %source_s12242
  %valid_s12243 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-templates.adb:446:7]
  ; VAR Item : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__templates__template_access, i64 40)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t6, i8 0, i64 40, i1 false)  ; access subcomponents = null
  %t7 = add i32 0, 0
  %t10 = icmp sge i32 %t7, 0
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L789, label %L788, !prof !1
L788:
  br label %L790
L790:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L789:
  %t14 = getelementptr i8, ptr %t6, i64 32  ; Operation_Total default
  store i32 %t7, ptr %t14
  %t15 = add i32 0, 0
  %t18 = icmp sge i32 %t15, 0
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L792, label %L791, !prof !1
L791:
  br label %L790  ; bound check
L792:
  %t21 = getelementptr i8, ptr %t6, i64 36  ; Error_At default
  store i32 %t15, ptr %t21
  %t22 = getelementptr i8, ptr %t6, i64 0  ; Source
  store {ptr, ptr} zeroinitializer, ptr %t22  ; access default = null
  %t23 = getelementptr i8, ptr %t6, i64 16  ; Operations
  store {ptr, ptr} zeroinitializer, ptr %t23  ; access default = null
  store ptr %t6, ptr %item_s12244
  ; [sparrow-templates.adb:448:7]
  ; CALL Compile
  ; apply Compile (procedure)
  %t24 = load ptr, ptr %item_s12244
  %t25 = icmp eq ptr %t24, null
  br i1 %t25, label %L793, label %L794, !prof !0
L793:
  br label %L790  ; access check (null dereference)
L794:
  %t26 = load {ptr, ptr}, ptr %source_s12242
  %t29 = load i8, ptr %valid_s12243
  store i8 %t29, ptr %t28  ; copy-in
  call void @sparrow__templates__compile_s3604467084(ptr %t24, {ptr, ptr} %t26, ptr %t28)
  %t30 = load i8, ptr %t28  ; copy-out
  %t33 = sext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 1
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L796, label %L795, !prof !1
L795:
  br label %L790  ; bound check
L796:
  store i8 %t30, ptr %valid_s12243  ; OUT param copy-back
  ; [sparrow-templates.adb:449:7]
  ; IF statement
  ; -- evaluate condition
  %t37 = load i8, ptr %valid_s12243
  %t39 = icmp ne i8 %t37, 0
  %t40 = xor i1 %t39, 1
  %t38 = zext i1 %t40 to i8
  %t41 = icmp ne i8 %t38, 0
  br i1 %t41, label %L798, label %L799  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L798:
  ; [sparrow-templates.adb:450:10]
  ; CALL Free
  ; apply Free (procedure)
  %t42 = load ptr, ptr %item_s12244
  %t43 = icmp eq ptr %t42, null
  br i1 %t43, label %L800, label %L801, !prof !0
L800:
  br label %L790  ; access check (null dereference)
L801:
  call void @sparrow__templates__free_s3133166999(ptr %t42)
  ; [sparrow-templates.adb:451:10]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t45 = load ptr, ptr %item_s12244
  %t46 = icmp eq ptr %t45, null
  br i1 %t46, label %L802, label %L803
L803:
  %t47 = add i64 0, 40  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__template_access, ptr %t45, i64 %t47)
  br label %L802
L802:
  store ptr null, ptr %item_s12244
  ; [sparrow-templates.adb:452:10]
  ; RETURN from Add
  ret void
L799:
  br label %L797
  ; -- END IF
L797:
  ; [sparrow-templates.adb:455:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t48 = add i32 0, 1
  %t50 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t51 = load i32, ptr %t50  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t48, %t51
  br i1 %Index.range.null, label %L807, label %L804, !prof !5  ; -> loop.exit / loop.init
L804:
  store i32 %t48, ptr %index_s12245
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L805
L805:
  %t54 = load i32, ptr %index_s12245
  ; [sparrow-templates.adb:456:10]
  ; IF statement
  ; -- evaluate condition
  %t56 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t57 = load {ptr, ptr}, ptr %t56  ; .Items
  %a.data = extractvalue {ptr, ptr} %t57, 0
  %a.bounds = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t64 = icmp eq ptr %a.data, null
  br i1 %t64, label %L809, label %L810, !prof !0
L809:
  br label %L790  ; access check (null dereference)
L810:
  %t65 = load i32, ptr %index_s12245
  %a.last = sext i32 %t65 to i64
  %t67 = sext i32 %a1.first to i64
  %t68 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t67  ; index - first
  %t70 = sub i64 %t68, %t67
  %t71 = add i64 %t70, 1
  %t72 = icmp slt i64 %t71, 1
  %index.room = select i1 %t72, i64 0, i64 %t71  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L811, label %L812, !prof !0
L811:
  br label %L790  ; index check failed
L812:
  %t75 = sext i32 %t65 to i64
  %t76 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t75, %t76  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t79 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t80 = load {ptr, ptr}, ptr %t79  ; .Name
  %a.data.82 = extractvalue {ptr, ptr} %t80, 0
  %t83 = icmp eq ptr %a.data.82, null
  br i1 %t83, label %L813, label %L814, !prof !0
L813:
  br label %L790  ; access check (null dereference)
L814:
  ; apply Str (type conversion)
  %t84 = load {ptr, ptr}, ptr %name_s12241
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t92 = icmp sle i32 %a1.first.87, %a1.last.89
  %t93 = icmp slt i32 %a1.first.87, 1
  %t94 = icmp sgt i32 %a1.first.87, 2147483647
  %t95 = or i1 %t93, %t94  ; low bound outside index subtype
  %t96 = icmp slt i32 %a1.last.89, 1
  %t97 = icmp sgt i32 %a1.last.89, 2147483647
  %t98 = or i1 %t96, %t97  ; high bound outside index subtype
  %t99 = or i1 %t95, %t98
  %t100 = and i1 %t92, %t99  ; non-null dim bound outside index subtype
  br i1 %t100, label %L815, label %L816, !prof !0
L815:
  br label %L790  ; array bound outside target index subtype
L816:
  %a.bounds.101 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t106 = sext i32 %a1.first.103 to i64
  %t107 = sext i32 %a1.last.105 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %a.bounds.112 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %t117 = sext i32 %a1.first.114 to i64
  %t118 = sext i32 %a1.last.116 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = icmp eq i64 %t111, %t122
  %a.data.124 = extractvalue {ptr, ptr} %t80, 0
  %a.data.125 = extractvalue {ptr, ptr} %t84, 0
  %t126 = icmp eq i64 %t111, 0
  %t127 = icmp eq i64 %t122, 0
  %t128 = and i1 %t126, %t127
  store i1 %t123, ptr %t129
  br i1 %t123, label %L817, label %L818
L817:
  %t130 = call i32 @memcmp (ptr %a.data.124, ptr %a.data.125, i64 %t111)
  %t131 = icmp eq i32 %t130, 0
  store i1 %t131, ptr %t129
  br label %L818
L818:
  %t132 = load i1, ptr %t129
  %t133 = or i1 %t128, %t132
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br i1 %t135, label %L819, label %L820  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L819:
  ; [sparrow-templates.adb:457:13]
  ; CALL Free
  ; apply Free (procedure)
  %t137 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t138 = load {ptr, ptr}, ptr %t137  ; .Items
  %a.data.139 = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.140 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = icmp eq ptr %a.data.139, null
  br i1 %t145, label %L821, label %L822, !prof !0
L821:
  br label %L790  ; access check (null dereference)
L822:
  %t146 = load i32, ptr %index_s12245
  %a.last.147 = sext i32 %t146 to i64
  %t148 = sext i32 %a1.first.142 to i64
  %t149 = sext i32 %a1.last.144 to i64
  %index.offset.150 = sub i64 %a.last.147, %t148  ; index - first
  %t151 = sub i64 %t149, %t148
  %t152 = add i64 %t151, 1
  %t153 = icmp slt i64 %t152, 1
  %index.room.154 = select i1 %t153, i64 0, i64 %t152  ; the elements
  %index.outside.155 = icmp uge i64 %index.offset.150, %index.room.154
  br i1 %index.outside.155, label %L823, label %L824, !prof !0
L823:
  br label %L790  ; index check failed
L824:
  %t156 = sext i32 %t146 to i64
  %t157 = sext i32 %a1.first.142 to i64
  %elt.offset.158 = sub nsw i64 %t156, %t157  ; index - A'FIRST
  %a.elt.addr.159 = getelementptr inbounds [24 x i8], ptr %a.data.139, i64 %elt.offset.158  ; &A (I) (composite component)
  %t160 = getelementptr i8, ptr %a.elt.addr.159, i64 16  ; field
  %t161 = load ptr, ptr %t160  ; .Item
  %t162 = icmp eq ptr %t161, null
  br i1 %t162, label %L825, label %L826, !prof !0
L825:
  br label %L790  ; access check (null dereference)
L826:
  call void @sparrow__templates__free_s3133166999(ptr %t161)
  ; [sparrow-templates.adb:458:13]
  ; CALL Free
  ; apply Free (procedure)
  %t164 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t165 = load {ptr, ptr}, ptr %t164  ; .Items
  %a.data.166 = extractvalue {ptr, ptr} %t165, 0
  %a.bounds.167 = extractvalue {ptr, ptr} %t165, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %t172 = icmp eq ptr %a.data.166, null
  br i1 %t172, label %L827, label %L828, !prof !0
L827:
  br label %L790  ; access check (null dereference)
L828:
  %t173 = load i32, ptr %index_s12245
  %a.last.174 = sext i32 %t173 to i64
  %t175 = sext i32 %a1.first.169 to i64
  %t176 = sext i32 %a1.last.171 to i64
  %index.offset.177 = sub i64 %a.last.174, %t175  ; index - first
  %t178 = sub i64 %t176, %t175
  %t179 = add i64 %t178, 1
  %t180 = icmp slt i64 %t179, 1
  %index.room.181 = select i1 %t180, i64 0, i64 %t179  ; the elements
  %index.outside.182 = icmp uge i64 %index.offset.177, %index.room.181
  br i1 %index.outside.182, label %L829, label %L830, !prof !0
L829:
  br label %L790  ; index check failed
L830:
  %t183 = sext i32 %t173 to i64
  %t184 = sext i32 %a1.first.169 to i64
  %elt.offset.185 = sub nsw i64 %t183, %t184  ; index - A'FIRST
  %a.elt.addr.186 = getelementptr inbounds [24 x i8], ptr %a.data.166, i64 %elt.offset.185  ; &A (I) (composite component)
  %t187 = getelementptr i8, ptr %a.elt.addr.186, i64 16  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t188 = load ptr, ptr %t187
  %t189 = icmp eq ptr %t188, null
  br i1 %t189, label %L831, label %L832
L832:
  %t190 = add i64 0, 40  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__template_access, ptr %t188, i64 %t190)
  br label %L831
L831:
  store ptr null, ptr %t187
  ; [sparrow-templates.adb:459:13]
  ; ASSIGN .Item :=
  %t192 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t193 = load {ptr, ptr}, ptr %t192  ; .Items
  %a.data.194 = extractvalue {ptr, ptr} %t193, 0
  %a.bounds.195 = extractvalue {ptr, ptr} %t193, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %t200 = icmp eq ptr %a.data.194, null
  br i1 %t200, label %L833, label %L834, !prof !0
L833:
  br label %L790  ; access check (null dereference)
L834:
  %t201 = load i32, ptr %index_s12245
  %a.last.202 = sext i32 %t201 to i64
  %t203 = sext i32 %a1.first.197 to i64
  %t204 = sext i32 %a1.last.199 to i64
  %index.offset.205 = sub i64 %a.last.202, %t203  ; index - first
  %t206 = sub i64 %t204, %t203
  %t207 = add i64 %t206, 1
  %t208 = icmp slt i64 %t207, 1
  %index.room.209 = select i1 %t208, i64 0, i64 %t207  ; the elements
  %index.outside.210 = icmp uge i64 %index.offset.205, %index.room.209
  br i1 %index.outside.210, label %L835, label %L836, !prof !0
L835:
  br label %L790  ; index check failed
L836:
  %t211 = sext i32 %t201 to i64
  %t212 = sext i32 %a1.first.197 to i64
  %elt.offset.213 = sub nsw i64 %t211, %t212  ; index - A'FIRST
  %a.elt.addr.214 = getelementptr inbounds [24 x i8], ptr %a.data.194, i64 %elt.offset.213  ; &A (I) (composite component)
  %t215 = getelementptr i8, ptr %a.elt.addr.214, i64 16  ; field
  %t216 = load ptr, ptr %item_s12244
  store ptr %t216, ptr %t215  ; assignment
  ; [sparrow-templates.adb:460:13]
  ; RETURN from Add
  ret void
L820:
  br label %L808
  ; -- END IF
L808:
  br label %L806
L806:
  %Index.at.last = icmp eq i32 %t54, %t51
  br i1 %Index.at.last, label %L807, label %L837  ; -> loop.exit / loop.inc
L837:
  %t218 = add nsw i32 %t54, 1
  store i32 %t218, ptr %index_s12245
  br label %L805
L807:
  ; [sparrow-templates.adb:464:7]
  ; IF statement
  ; -- evaluate condition
  %t220 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t221 = load {ptr, ptr}, ptr %t220  ; .Items
  %t222 = inttoptr i64 0 to ptr
  %t224 = extractvalue {ptr, ptr} %t221, 0
  %t223 = icmp eq ptr %t224, %t222
  %t225 = zext i1 %t223 to i8
  %t226 = icmp ne i8 %t225, 0
  br label %Lorelse_check841
Lorelse_check841:
  br i1 %t226, label %Lorelse_done840, label %Lorelse_right839
Lorelse_right839:
  %t228 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t229 = load i32, ptr %t228  ; .Total
  %t232 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t233 = load {ptr, ptr}, ptr %t232  ; .Items
  %a.data.234 = extractvalue {ptr, ptr} %t233, 0
  %t235 = icmp eq ptr %a.data.234, null
  br i1 %t235, label %L842, label %L843, !prof !0
L842:
  br label %L790  ; access-to-object attribute prefix is null
L843:
  %a.bounds.236 = extractvalue {ptr, ptr} %t233, 1
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = icmp eq i32 %t229, %a1.last.238
  %t240 = zext i1 %t239 to i8
  %t241 = icmp ne i8 %t240, 0
  br label %Lorelse_merge844
Lorelse_merge844:
  br label %Lorelse_done840
Lorelse_done840:
  %t242 = phi i1 [ true, %Lorelse_check841 ], [ %t241, %Lorelse_merge844 ]
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L845, label %L846  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L845:
  ; [sparrow-templates.adb:465:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-templates.adb:466:13]
  ; CONST Larger : {ptr, ptr}
  ; [sparrow-templates.adb:467:46]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t247 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t248 = load {ptr, ptr}, ptr %t247  ; .Items
  %t249 = inttoptr i64 0 to ptr
  %t251 = extractvalue {ptr, ptr} %t248, 0
  %t250 = icmp eq ptr %t251, %t249
  %t252 = zext i1 %t250 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L848, label %L849  ; IF expression condition
L848:
  %t254 = add i32 0, 16
  br label %L850
L850:
  br label %L847
L849:
  %t255 = add i32 0, 2
  %t258 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t259 = load {ptr, ptr}, ptr %t258  ; .Items
  %a.data.260 = extractvalue {ptr, ptr} %t259, 0
  %t261 = icmp eq ptr %a.data.260, null
  br i1 %t261, label %L851, label %L852, !prof !0
L851:
  br label %L790  ; access-to-object attribute prefix is null
L852:
  %a.bounds.262 = extractvalue {ptr, ptr} %t259, 1
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t266 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t255, i32 %a1.last.264)
  %t267 = extractvalue {i32, i1} %t266, 0
  %t268 = extractvalue {i32, i1} %t266, 1
  br i1 %t268, label %L853, label %L854, !prof !0
L853:
  br label %L790  ; arithmetic overflow
L854:
  br label %L855
L855:
  br label %L847
L847:
  %t269 = phi i32 [ %t254, %L850 ], [ %t267, %L855 ]
  %t270 = icmp sgt i32 1, %t269
  br i1 %t270, label %L856, label %L857
L857:
  %t273 = icmp sge i32 1, 1
  %t274 = icmp sle i32 1, 2147483647
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L859, label %L858, !prof !1
L858:
  br label %L790  ; bound check
L859:
  %t278 = icmp sge i32 %t269, 1
  %t279 = icmp sle i32 %t269, 2147483647
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L861, label %L860, !prof !1
L860:
  br label %L790  ; bound check
L861:
  br label %L856
L856:
  %t281 = sext i32 1 to i64
  %t282 = sext i32 %t269 to i64
  %t283 = sub i64 %t282, %t281
  %t284 = add i64 %t283, 1
  %t285 = icmp sgt i64 %t281, %t282
  %t286 = select i1 %t285, i64 0, i64 %t284
  %t287 = mul i64 %t286, 24  ; * element size
  %t288 = add i64 %t287, 8  ; the bounds lead the elements
  %t289 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__templates__named_template_list_access, i64 %t288)  ; collection pool
  %t290 = getelementptr i8, ptr %t289, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t290, i8 0, i64 %t287, i1 false)  ; array defaults
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %t289, i32 0
  store i32 1, ptr %a1.first.addr.291
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %t289, i32 1
  store i32 %t269, ptr %a1.last.addr.292
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t290, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t289, 1
  store {ptr, ptr} %fat, ptr %larger_s12246
  ; [sparrow-templates.adb:469:13]
  ; IF statement
  ; -- evaluate condition
  %t296 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t297 = load {ptr, ptr}, ptr %t296  ; .Items
  %t298 = inttoptr i64 0 to ptr
  %t300 = extractvalue {ptr, ptr} %t297, 0
  %t299 = icmp ne ptr %t300, %t298
  %t301 = zext i1 %t299 to i8
  %t302 = icmp ne i8 %t301, 0
  br i1 %t302, label %L863, label %L864  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L863:
  ; [sparrow-templates.adb:470:16]
  ; ASSIGN indexed/slice :=
  %t303 = load {ptr, ptr}, ptr %larger_s12246
  %a.data.304 = extractvalue {ptr, ptr} %t303, 0
  %a.bounds.305 = extractvalue {ptr, ptr} %t303, 1
  %a1.first.addr.306 = getelementptr inbounds i32, ptr %a.bounds.305, i32 0
  %a1.first.307 = load i32, ptr %a1.first.addr.306
  %a1.last.addr.308 = getelementptr inbounds i32, ptr %a.bounds.305, i32 1
  %a1.last.309 = load i32, ptr %a1.last.addr.308
  %t310 = icmp eq ptr %a.data.304, null
  br i1 %t310, label %L865, label %L866, !prof !0
L865:
  br label %L790  ; access check (null dereference)
L866:
  %t311 = add i32 0, 1
  %t313 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t314 = load i32, ptr %t313  ; .Total
  %t315 = sext i32 %t311 to i64
  %t316 = sext i32 %t314 to i64
  %t317 = sext i32 %a1.first.307 to i64
  %t318 = sext i32 %a1.last.309 to i64
  %t319 = icmp slt i64 %t315, %t317
  %t320 = icmp sgt i64 %t315, %t318
  %t321 = or i1 %t319, %t320
  %t322 = icmp slt i64 %t316, %t317
  %t323 = or i1 %t321, %t322
  %t324 = icmp sgt i64 %t316, %t318
  %t325 = or i1 %t323, %t324
  %t326 = icmp sle i64 %t315, %t316
  %t327 = and i1 %t325, %t326
  br i1 %t327, label %L867, label %L868, !prof !0
L867:
  br label %L790  ; slice bound outside array
L868:
  %t328 = sub i64 %t315, %t317  ; slice start - array low
  %t329 = sext i64 %t315 to i128
  %t330 = sext i64 %t316 to i128
  %t331 = sub i128 %t330, %t329
  %t332 = add i128 %t331, 1
  %t333 = icmp sgt i128 %t329, %t330
  %t334 = select i1 %t333, i128 0, i128 %t332
  %t335 = trunc i128 %t334 to i64
  %t337 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t338 = load {ptr, ptr}, ptr %t337  ; .Items
  %a.data.339 = extractvalue {ptr, ptr} %t338, 0
  %a.bounds.340 = extractvalue {ptr, ptr} %t338, 1
  %a1.first.addr.341 = getelementptr inbounds i32, ptr %a.bounds.340, i32 0
  %a1.first.342 = load i32, ptr %a1.first.addr.341
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.340, i32 1
  %a1.last.344 = load i32, ptr %a1.last.addr.343
  %t345 = icmp eq ptr %a.data.339, null
  br i1 %t345, label %L869, label %L870, !prof !0
L869:
  br label %L790  ; access check (null dereference)
L870:
  %t346 = add i32 0, 1
  %t348 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t349 = load i32, ptr %t348  ; .Total
  %t350 = sext i32 %t346 to i64
  %t351 = sext i32 %t349 to i64
  %t352 = sext i32 %a1.first.342 to i64
  %t353 = sext i32 %a1.last.344 to i64
  %t354 = icmp slt i64 %t350, %t352
  %t355 = icmp sgt i64 %t350, %t353
  %t356 = or i1 %t354, %t355
  %t357 = icmp slt i64 %t351, %t352
  %t358 = or i1 %t356, %t357
  %t359 = icmp sgt i64 %t351, %t353
  %t360 = or i1 %t358, %t359
  %t361 = icmp sle i64 %t350, %t351
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L871, label %L872, !prof !0
L871:
  br label %L790  ; slice bound outside array
L872:
  %t363 = sub i64 %t350, %t352  ; slice start - array low
  %t364 = sext i64 %t350 to i128
  %t365 = sext i64 %t351 to i128
  %t366 = sub i128 %t365, %t364
  %t367 = add i128 %t366, 1
  %t368 = icmp sgt i128 %t364, %t365
  %t369 = select i1 %t368, i128 0, i128 %t367
  %t370 = trunc i128 %t369 to i64
  %t371 = icmp ne i64 %t370, %t335
  br i1 %t371, label %L873, label %L874, !prof !0
L873:
  br label %L790  ; length check failed
L874:
  %a.elt.addr.372 = getelementptr inbounds [24 x i8], ptr %a.data.304, i64 %t328  ; &A (component)
  %a.elt.addr.373 = getelementptr inbounds [24 x i8], ptr %a.data.339, i64 %t363  ; &A (component)
  %t374 = mul i64 %t335, 24  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.372, ptr %a.elt.addr.373, i64 %t374, i1 false)
  ; [sparrow-templates.adb:471:16]
  ; CALL Free
  ; apply Free (procedure)
  %t376 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.377 = load {ptr, ptr}, ptr %t376
  %a.data.378 = extractvalue {ptr, ptr} %fat.377, 0
  %t379 = icmp eq ptr %a.data.378, null
  br i1 %t379, label %L875, label %L876
L876:
  %a.bounds.380 = extractvalue {ptr, ptr} %fat.377, 1
  %a1.first.addr.381 = getelementptr inbounds i32, ptr %a.bounds.380, i32 0
  %a1.first.382 = load i32, ptr %a1.first.addr.381
  %a1.last.addr.383 = getelementptr inbounds i32, ptr %a.bounds.380, i32 1
  %a1.last.384 = load i32, ptr %a1.last.addr.383
  %t385 = sext i32 %a1.first.382 to i64
  %t386 = sext i32 %a1.last.384 to i64
  %t387 = sub i64 %t386, %t385
  %t388 = add i64 %t387, 1
  %t389 = icmp sgt i64 %t385, %t386
  %t390 = select i1 %t389, i64 0, i64 %t388
  %t391 = icmp slt i64 %t390, 0
  %t392 = select i1 %t391, i64 0, i64 %t390
  %t393 = mul i64 %t392, 24  ; * element size
  %t394 = add i64 %t393, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__named_template_list_access, ptr %a.bounds.380, i64 %t394)
  br label %L875
L875:
  store {ptr, ptr} zeroinitializer, ptr %t376
  br label %L862
L864:
  br label %L862
  ; -- END IF
L862:
  ; [sparrow-templates.adb:473:13]
  ; ASSIGN .Items :=
  %t396 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t397 = load {ptr, ptr}, ptr %larger_s12246
  store {ptr, ptr} %t397, ptr %t396  ; assignment
  br label %L838
L846:
  br label %L838
  ; -- END IF
L838:
  ; [sparrow-templates.adb:476:7]
  ; ASSIGN .Total :=
  %t399 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t401 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t402 = load i32, ptr %t401  ; .Total
  %t403 = add i32 0, 1
  %t405 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t402, i32 %t403)
  %t406 = extractvalue {i32, i1} %t405, 0
  %t407 = extractvalue {i32, i1} %t405, 1
  br i1 %t407, label %L877, label %L878, !prof !0
L877:
  br label %L790  ; arithmetic overflow
L878:
  %t410 = icmp sge i32 %t406, 0
  %t411 = icmp sle i32 %t406, 2147483647
  %t412 = and i1 %t410, %t411
  br i1 %t412, label %L880, label %L879, !prof !1
L879:
  br label %L790  ; bound check
L880:
  store i32 %t406, ptr %t399  ; assignment
  ; [sparrow-templates.adb:477:7]
  ; ASSIGN indexed/slice :=
  %t414 = getelementptr i8, ptr %this_s12240, i64 0  ; field
  %t415 = load {ptr, ptr}, ptr %t414  ; .Items
  %a.data.416 = extractvalue {ptr, ptr} %t415, 0
  %a.bounds.417 = extractvalue {ptr, ptr} %t415, 1
  %a1.first.addr.418 = getelementptr inbounds i32, ptr %a.bounds.417, i32 0
  %a1.first.419 = load i32, ptr %a1.first.addr.418
  %a1.last.addr.420 = getelementptr inbounds i32, ptr %a.bounds.417, i32 1
  %a1.last.421 = load i32, ptr %a1.last.addr.420
  %t422 = icmp eq ptr %a.data.416, null
  br i1 %t422, label %L881, label %L882, !prof !0
L881:
  br label %L790  ; access check (null dereference)
L882:
  %t424 = getelementptr i8, ptr %this_s12240, i64 16  ; field
  %t425 = load i32, ptr %t424  ; .Total
  %a.last.426 = sext i32 %t425 to i64
  %t427 = sext i32 %a1.first.419 to i64
  %t428 = sext i32 %a1.last.421 to i64
  %index.offset.429 = sub i64 %a.last.426, %t427  ; index - first
  %t430 = sub i64 %t428, %t427
  %t431 = add i64 %t430, 1
  %t432 = icmp slt i64 %t431, 1
  %index.room.433 = select i1 %t432, i64 0, i64 %t431  ; the elements
  %index.outside.434 = icmp uge i64 %index.offset.429, %index.room.433
  br i1 %index.outside.434, label %L883, label %L884, !prof !0
L883:
  br label %L790  ; index check failed
L884:
  %t435 = sext i32 %t425 to i64
  %t436 = sext i32 %a1.first.419 to i64
  %elt.offset.437 = sub nsw i64 %t435, %t436  ; index - A'FIRST
  %a.elt.addr.438 = getelementptr inbounds [24 x i8], ptr %a.data.416, i64 %elt.offset.437  ; &A (I) (composite component)
  %t440 = getelementptr i8, ptr %t439, i64 0  ; field
  ; apply Str (type conversion)
  %t441 = load {ptr, ptr}, ptr %name_s12241
  %a.bounds.442 = extractvalue {ptr, ptr} %t441, 1
  %a1.first.addr.443 = getelementptr inbounds i32, ptr %a.bounds.442, i32 0
  %a1.first.444 = load i32, ptr %a1.first.addr.443
  %a1.last.addr.445 = getelementptr inbounds i32, ptr %a.bounds.442, i32 1
  %a1.last.446 = load i32, ptr %a1.last.addr.445
  %t449 = icmp sle i32 %a1.first.444, %a1.last.446
  %t450 = icmp slt i32 %a1.first.444, 1
  %t451 = icmp sgt i32 %a1.first.444, 2147483647
  %t452 = or i1 %t450, %t451  ; low bound outside index subtype
  %t453 = icmp slt i32 %a1.last.446, 1
  %t454 = icmp sgt i32 %a1.last.446, 2147483647
  %t455 = or i1 %t453, %t454  ; high bound outside index subtype
  %t456 = or i1 %t452, %t455
  %t457 = and i1 %t449, %t456  ; non-null dim bound outside index subtype
  br i1 %t457, label %L885, label %L886, !prof !0
L885:
  br label %L790  ; array bound outside target index subtype
L886:
  %a.bounds.458 = extractvalue {ptr, ptr} %t441, 1
  %a1.first.addr.459 = getelementptr inbounds i32, ptr %a.bounds.458, i32 0
  %a1.first.460 = load i32, ptr %a1.first.addr.459
  %a1.last.addr.461 = getelementptr inbounds i32, ptr %a.bounds.458, i32 1
  %a1.last.462 = load i32, ptr %a1.last.addr.461
  %t463 = icmp sgt i32 %a1.first.460, %a1.last.462
  br i1 %t463, label %L887, label %L888
L888:
  %t466 = icmp sge i32 %a1.first.460, 1
  %t467 = icmp sle i32 %a1.first.460, 2147483647
  %t468 = and i1 %t466, %t467
  br i1 %t468, label %L890, label %L889, !prof !1
L889:
  br label %L790  ; bound check
L890:
  %t471 = icmp sge i32 %a1.last.462, 1
  %t472 = icmp sle i32 %a1.last.462, 2147483647
  %t473 = and i1 %t471, %t472
  br i1 %t473, label %L892, label %L891, !prof !1
L891:
  br label %L790  ; bound check
L892:
  br label %L887
L887:
  %t474 = sext i32 %a1.first.460 to i64
  %t475 = sext i32 %a1.last.462 to i64
  %t476 = sub i64 %t475, %t474
  %t477 = add i64 %t476, 1
  %t478 = icmp sgt i64 %t474, %t475
  %t479 = select i1 %t478, i64 0, i64 %t477
  %a.data.480 = extractvalue {ptr, ptr} %t441, 0
  %t481 = add i64 %t479, 8  ; the bounds lead the elements
  %t482 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t481)  ; collection pool
  %t483 = getelementptr i8, ptr %t482, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t483, ptr %a.data.480, i64 %t479, i1 false)
  %a1.first.addr.484 = getelementptr inbounds i32, ptr %t482, i32 0
  store i32 %a1.first.460, ptr %a1.first.addr.484
  %a1.last.addr.485 = getelementptr inbounds i32, ptr %t482, i32 1
  store i32 %a1.last.462, ptr %a1.last.addr.485
  %fat.data.486 = insertvalue {ptr, ptr} undef, ptr %t483, 0
  %fat.487 = insertvalue {ptr, ptr} %fat.data.486, ptr %t482, 1
  store {ptr, ptr} %fat.487, ptr %t440
  %t488 = getelementptr i8, ptr %t439, i64 16  ; field
  %t489 = load ptr, ptr %item_s12244
  store ptr %t489, ptr %t488
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.438, ptr %t439, i64 24, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Read_File
  ; [sparrow-templates.adb:481:4]
; ============================================================
define void @sparrow__templates__read_file_s3353847186({ptr, ptr} %p0, ptr nonnull noalias %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) personality ptr @__ada_personality {
entry:
  %path_s12248 = alloca {ptr, ptr}
  %size_s12251 = alloca i64
  %t6 = alloca ptr
  %t121 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L894, label %L893, !prof !1  ; stack extent probe
L893:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L894
L894:
  store {ptr, ptr} %p0, ptr %path_s12248
  %into_s12249 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %read_s12250 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-templates.adb:482:7]
  ; VAR Size : i64
  ; -- setup exception handler for statement part
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L896
L898:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L897
L896:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-templates.adb:484:7]
  ; ASSIGN Into :=
  %t8 = inttoptr i64 0 to ptr
  %t11 = icmp eq ptr %t8, null
  br i1 %t11, label %L901, label %L900
L900:
  %t12 = load {ptr, ptr}, ptr %t8
  br label %L902
L901:
  br label %L902
L902:
  %t10 = phi {ptr, ptr} [ %t12, %L900 ], [ zeroinitializer, %L901 ]
  store {ptr, ptr} %t10, ptr %into_s12249  ; assignment
  ; [sparrow-templates.adb:485:7]
  ; ASSIGN Read :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %read_s12250  ; assignment
  ; [sparrow-templates.adb:486:7]
  ; ASSIGN Size :=
  ; apply Size (function)
  %t15 = load {ptr, ptr}, ptr %path_s12248
  %t16 = invoke i64 @sparrow__os__size_s3864825756({ptr, ptr} %t15)
          to label %L903 unwind label %L899
L903:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t16, ptr %size_s12251  ; assignment
  ; [sparrow-templates.adb:487:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i64, ptr %size_s12251
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t20 = sext i32 1073741824 to i64
  %t21 = icmp sgt i64 %t18, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L905, label %L906  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L905:
  ; [sparrow-templates.adb:488:10]
  ; RETURN from Read_File
  ret void
L906:
  br label %L904
  ; -- END IF
L904:
  ; [sparrow-templates.adb:490:7]
  ; ASSIGN Into :=
  ; apply NATURAL (type conversion)
  %t25 = load i64, ptr %size_s12251
  %t28 = sext i32 0 to i64
  %t29 = sext i32 2147483647 to i64
  %t30 = icmp sge i64 %t25, %t28
  %t31 = icmp sle i64 %t25, %t29
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L908, label %L907, !prof !1
L907:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  %t34 = inttoptr i64 %t33 to ptr
  store ptr %t34, ptr @__current_exception  ; bound check
  %t35 = load ptr, ptr @__pending_detail
  store ptr %t35, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L908:
  %t36 = trunc i64 %t25 to i32
  %t37 = icmp sgt i32 1, %t36
  br i1 %t37, label %L909, label %L910
L910:
  %t40 = icmp sge i32 1, 1
  %t41 = icmp sle i32 1, 2147483647
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L912, label %L911, !prof !1
L911:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; bound check
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L912:
  %t48 = icmp sge i32 %t36, 1
  %t49 = icmp sle i32 %t36, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L914, label %L913, !prof !1
L913:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; bound check
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L914:
  br label %L909
L909:
  %t54 = sext i32 1 to i64
  %t55 = sext i32 %t36 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 %t59, 8  ; the bounds lead the elements
  %t61 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t60)  ; collection pool
          to label %L915 unwind label %L899
L915:
  %t62 = getelementptr i8, ptr %t61, i64 8  ; past the bounds
  %a1.first.addr = getelementptr inbounds i32, ptr %t61, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t61, i32 1
  store i32 %t36, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t61, 1
  store {ptr, ptr} %fat, ptr %into_s12249  ; assignment
  ; [sparrow-templates.adb:491:7]
  ; ASSIGN Read :=
  %t68 = load i64, ptr %size_s12251
  %t69 = add i32 0, 0
  %t71 = sext i32 %t69 to i64
  %t70 = icmp eq i64 %t68, %t71
  %t72 = zext i1 %t70 to i8
  %t73 = icmp ne i8 %t72, 0
  br label %Lorelse_check918
Lorelse_check918:
  br i1 %t73, label %Lorelse_done917, label %Lorelse_right916
Lorelse_right916:
  ; apply Read_Part (function)
  %t74 = load {ptr, ptr}, ptr %path_s12248
  %t75 = add i32 0, 0
  %t76 = sext i32 %t75 to i64
  %t78 = load {ptr, ptr}, ptr %into_s12249
  %a.data = extractvalue {ptr, ptr} %t78, 0
  %t80 = icmp eq ptr %a.data, null
  br i1 %t80, label %L919, label %L920, !prof !0
L919:
  %t81 = ptrtoint ptr @__exc.constraint_error to i64
  %t82 = inttoptr i64 %t81 to ptr
  store ptr %t82, ptr @__current_exception  ; access check (null dereference)
  %t83 = load ptr, ptr @__pending_detail
  store ptr %t83, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L920:
  %a.data.84 = extractvalue {ptr, ptr} %t78, 0
  %t77 = ptrtoint ptr %a.data.84 to i64  ; 'ADDRESS (component)
  ; apply NATURAL (type conversion)
  %t85 = load i64, ptr %size_s12251
  %t88 = sext i32 0 to i64
  %t89 = sext i32 2147483647 to i64
  %t90 = icmp sge i64 %t85, %t88
  %t91 = icmp sle i64 %t85, %t89
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L922, label %L921, !prof !1
L921:
  %t93 = ptrtoint ptr @__exc.constraint_error to i64
  %t94 = inttoptr i64 %t93 to ptr
  store ptr %t94, ptr @__current_exception  ; bound check
  %t95 = load ptr, ptr @__pending_detail
  store ptr %t95, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L922:
  %t96 = trunc i64 %t85 to i32
  %t97 = invoke i32 @sparrow__os__read_part_s4114207478({ptr, ptr} %t74, i64 %t76, i64 %t77, i32 %t96)
          to label %L923 unwind label %L899
L923:
  ; apply NATURAL (type conversion)
  %t98 = load i64, ptr %size_s12251
  %t101 = sext i32 0 to i64
  %t102 = sext i32 2147483647 to i64
  %t103 = icmp sge i64 %t98, %t101
  %t104 = icmp sle i64 %t98, %t102
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L925, label %L924, !prof !1
L924:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  %t107 = inttoptr i64 %t106 to ptr
  store ptr %t107, ptr @__current_exception  ; bound check
  %t108 = load ptr, ptr @__pending_detail
  store ptr %t108, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L898
L925:
  %t109 = trunc i64 %t98 to i32
  %t110 = icmp eq i32 %t97, %t109
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br label %Lorelse_merge926
Lorelse_merge926:
  br label %Lorelse_done917
Lorelse_done917:
  %t113 = phi i1 [ true, %Lorelse_check918 ], [ %t112, %Lorelse_merge926 ]
  %t114 = zext i1 %t113 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t114, ptr %read_s12250  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L895
L899:
  %t116 = landingpad { ptr, i32 }
          cleanup
  br label %L898
L897:
  ; -- EXCEPTION handler entry (L897)
  %t117 = call i64 @__ada_current_exception()
  %t118 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  %t119 = icmp eq i64 %t117, %t118
  br i1 %t119, label %L928, label %L927
L928:
  ; [sparrow-templates.adb:494:10]
  ; CALL Free
  ; apply Free (procedure)
  %t122 = load {ptr, ptr}, ptr %into_s12249
  store {ptr, ptr} %t122, ptr %t121  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t121)
  %t123 = load {ptr, ptr}, ptr %t121  ; copy-out
  store {ptr, ptr} %t123, ptr %into_s12249  ; OUT param copy-back
  ; [sparrow-templates.adb:495:10]
  ; ASSIGN Read :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %read_s12250  ; assignment
  br label %L895
L927:
  call void @__ada_reraise()
  unreachable
L895:
  ret void
}


; ============================================================
; PROCEDURE Load_Directory
  ; [sparrow-templates.adb:498:4]
; ============================================================
define void @sparrow__templates__load_directory_s3570350276(ptr nonnull noalias dereferenceable(20) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %directory_s12253 = alloca {ptr, ptr}
  %extension_s12256 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %names_s12257 = alloca [24 x i8], align 8  ; record type
  %first_s12258 = alloca i32
  %ss.mark.34 = alloca { ptr, i64, i64 }
  %t37 = alloca ptr
  %t39 = alloca i32  ; finalization cursor
  %t41 = alloca ptr
  %t47 = alloca ptr  ; anonymous object
  store ptr null, ptr %t47
  %t50 = alloca ptr
  %t62 = alloca ptr
  %t76 = alloca ptr
  %t109 = alloca ptr
  %last_s12259 = alloca i32  ; loop parameter
  %ss.mark.128 = alloca { ptr, i64, i64 }
  %ss.mark.145 = alloca { ptr, i64, i64 }
  %file_name_s12260 = alloca {ptr, ptr}
  %source_s12261 = alloca {ptr, ptr}
  %read_s12262 = alloca i8, align 4
  %valid_s12263 = alloca i8, align 4
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t303 = alloca i1  ; whether the elements agree
  %ss.mark.313 = alloca { ptr, i64, i64 }
  %name_s12264 = alloca {ptr, ptr}
  %a.bounds.slot.368 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.391 = alloca [2 x i32]  ; bounds for 1 dims
  %t400 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t403 = alloca i8  ; copy-in/copy-out temp
  %t435 = alloca i8  ; copy-in/copy-out temp
  %t448 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t498 = alloca ptr
  %t508 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L930, label %L929, !prof !1  ; stack extent probe
L929:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L930
L930:
  %this_s12252 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %directory_s12253
  %loaded_s12254 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failed_s12255 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store {ptr, ptr} %p4, ptr %extension_s12256
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L931
L933:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L932
L931:
  ; [sparrow-templates.adb:505:7]
  ; VAR Names : ptr
  %t11 = getelementptr i8, ptr %names_s12257, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 24, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %names_s12257, i64 0
  %t13 = inttoptr i64 0 to ptr
  %t14 = getelementptr i8, ptr %t12, i64 4  ; Data default
  %t16 = icmp eq ptr %t13, null
  br i1 %t16, label %L936, label %L935
L935:
  %t17 = load {ptr, ptr}, ptr %t13
  br label %L937
L936:
  br label %L937
L937:
  %t15 = phi {ptr, ptr} [ %t17, %L935 ], [ zeroinitializer, %L936 ]
  store {ptr, ptr} %t15, ptr %t14
  %t18 = add i32 0, 0
  %t21 = icmp sge i32 %t18, 0
  %t22 = icmp sle i32 %t18, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L939, label %L938, !prof !1
L938:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; bound check
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L939:
  %t27 = getelementptr i8, ptr %t12, i64 20  ; Last default
  store i32 %t18, ptr %t27
  invoke void @sparrow__strings__str_unbound.initialize(ptr %names_s12257)
          to label %L940 unwind label %L934
L940:
  store i32 1, ptr %t7
  ; [sparrow-templates.adb:506:7]
  ; VAR First : i32
  %t29 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t29, ptr %first_s12258
  ; [sparrow-templates.adb:508:7]
  ; ASSIGN Loaded :=
  %t30 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t30, ptr %loaded_s12254  ; assignment
  ; [sparrow-templates.adb:509:7]
  ; ASSIGN Failed :=
  %t32 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t32, ptr %failed_s12255  ; assignment
  ; [sparrow-templates.adb:510:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.35 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.35, ptr %ss.mark.34
  ; -- setup exception handler for statement part
  %t36 = call ptr @__ada_master_current()
  store ptr %t36, ptr %t37
  br label %L942
L944:
  %t38 = load ptr, ptr %t37
  call void @__ada_master_unwind(ptr %t38)
  br label %L943
L942:
  ; -- BEGIN statements (covered by handler)
  store i32 0, ptr %t39
  %t40 = call ptr @__ada_master_current()
  store ptr %t40, ptr %t41
  br label %L946
L948:
  %t42 = load ptr, ptr %t41
  call void @__ada_master_unwind(ptr %t42)
  br label %L947
L946:
  ; [sparrow-templates.adb:511:10]
  ; ASSIGN Names :=
  ; apply To_Str_Unbound (function)
  ; apply File_Names (function)
  %t44 = load {ptr, ptr}, ptr %directory_s12253
  %t45 = invoke {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr} %t44)
          to label %L950 unwind label %L949
L950:
  %t46 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t45)
          to label %L951 unwind label %L949
L951:
  store ptr %t46, ptr %t47
  store i32 1, ptr %t39
  %t49 = call ptr @__ada_master_current()
  store ptr %t49, ptr %t50
  br label %L952
L954:
  %t51 = load ptr, ptr %t50
  call void @__ada_master_unwind(ptr %t51)
  br label %L953
L952:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %names_s12257)
          to label %L956 unwind label %L955
L956:
  call void @llvm.memcpy.p0.p0.i64(ptr %names_s12257, ptr %t46, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %names_s12257)
          to label %L957 unwind label %L955
L957:
  br label %L958
L955:
  %t52 = landingpad { ptr, i32 }
          cleanup
  br label %L954
L953:
  store i8 1, ptr @__finalize_failed
  br label %L958
L958:
  %t53 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L959, label %L960, !prof !0
L959:
  %t55 = ptrtoint ptr @__exc.program_error to i64
  %t56 = inttoptr i64 %t55 to ptr
  store ptr %t56, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t57 = load ptr, ptr @__pending_detail
  store ptr %t57, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L948
L960:
  br label %L961
L949:
  %t58 = landingpad { ptr, i32 }
          cleanup
  br label %L948
L947:
  %t59 = call i64 @__ada_current_exception()
  %t60 = load ptr, ptr @__reported_detail
  %t61 = call ptr @__ada_master_current()
  store ptr %t61, ptr %t62
  br label %L962
L964:
  %t63 = load ptr, ptr %t62
  call void @__ada_master_unwind(ptr %t63)
  br label %L963
L962:
  br label %L966
L966:
  %t64 = load i32, ptr %t39
  switch i32 %t64, label %L967 [ i32 1, label %L968 ]
L968:
  store i32 0, ptr %t39
  %t65 = load ptr, ptr %t47
  %t66 = icmp ne ptr %t65, null
  br i1 %t66, label %L969, label %L966
L969:
  store ptr null, ptr %t47
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t65)
          to label %L970 unwind label %L965
L970:
  br label %L966
L965:
  %t67 = landingpad { ptr, i32 }
          cleanup
  br label %L964
L963:
  store i8 1, ptr @__finalize_failed
  br label %L966
L967:
  %t68 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L971, label %L972, !prof !0
L971:
  %t70 = ptrtoint ptr @__exc.program_error to i64
  %t71 = inttoptr i64 %t70 to ptr
  store ptr %t71, ptr @__current_exception  ; a Finalize propagated an exception
  %t72 = load ptr, ptr @__pending_detail
  store ptr %t72, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L944
L972:
  store ptr %t60, ptr @__pending_detail  ; its message goes on too
  %t73 = inttoptr i64 %t59 to ptr
  store ptr %t73, ptr @__current_exception  ; propagates after finalization
  %t74 = load ptr, ptr @__pending_detail
  store ptr %t74, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L944
L961:
  %t75 = call ptr @__ada_master_current()
  store ptr %t75, ptr %t76
  br label %L973
L975:
  %t77 = load ptr, ptr %t76
  call void @__ada_master_unwind(ptr %t77)
  br label %L974
L973:
  br label %L977
L977:
  %t78 = load i32, ptr %t39
  switch i32 %t78, label %L978 [ i32 1, label %L979 ]
L979:
  store i32 0, ptr %t39
  %t79 = load ptr, ptr %t47
  %t80 = icmp ne ptr %t79, null
  br i1 %t80, label %L980, label %L977
L980:
  store ptr null, ptr %t47
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t79)
          to label %L981 unwind label %L976
L981:
  br label %L977
L976:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L975
L974:
  store i8 1, ptr @__finalize_failed
  br label %L977
L978:
  %t82 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L982, label %L983, !prof !0
L982:
  %t84 = ptrtoint ptr @__exc.program_error to i64
  %t85 = inttoptr i64 %t84 to ptr
  store ptr %t85, ptr @__current_exception  ; a Finalize propagated an exception
  %t86 = load ptr, ptr @__pending_detail
  store ptr %t86, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L944
L983:
  ; -- normal exit: leave the protected frame
  br label %L941
L943:
  ; -- EXCEPTION handler entry (L943)
  %t87 = call i64 @__ada_current_exception()
  %t88 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  %t89 = icmp eq i64 %t87, %t88
  br i1 %t89, label %L985, label %L984
L985:
  ; [sparrow-templates.adb:514:13]
  ; ASSIGN Failed :=
  %t90 = load i32, ptr %failed_s12255
  %t91 = add i32 0, 1
  %t93 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t90, i32 %t91)
  %t94 = extractvalue {i32, i1} %t93, 0
  %t95 = extractvalue {i32, i1} %t93, 1
  br i1 %t95, label %L986, label %L987, !prof !0
L986:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; arithmetic overflow
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L987:
  %t102 = icmp sge i32 %t94, 0
  %t103 = icmp sle i32 %t94, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L989, label %L988, !prof !1
L988:
  %t105 = ptrtoint ptr @__exc.constraint_error to i64
  %t106 = inttoptr i64 %t105 to ptr
  store ptr %t106, ptr @__current_exception  ; bound check
  %t107 = load ptr, ptr @__pending_detail
  store ptr %t107, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L989:
  store i32 %t94, ptr %failed_s12255  ; assignment
  ; [sparrow-templates.adb:515:13]
  ; RETURN from Load_Directory
  %t108 = call ptr @__ada_master_current()
  store ptr %t108, ptr %t109
  br label %L990
L992:
  %t110 = load ptr, ptr %t109
  call void @__ada_master_unwind(ptr %t110)
  br label %L991
L990:
  br label %L994
L994:
  %t111 = load i32, ptr %t7
  switch i32 %t111, label %L995 [ i32 1, label %L996 ]
L996:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %names_s12257)
          to label %L997 unwind label %L993
L997:
  br label %L994
L993:
  %t114 = landingpad { ptr, i32 }
          cleanup
  br label %L992
L991:
  store i8 1, ptr @__finalize_failed
  br label %L994
L995:
  %t115 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t116 = icmp ne i8 %t115, 0
  br i1 %t116, label %L998, label %L999, !prof !0
L998:
  %t117 = ptrtoint ptr @__exc.program_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; a Finalize propagated an exception
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L999:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L984:
  br label %L933  ; reraise into the enclosing frame
L941:
  %ss.mark.held.121 = load { ptr, i64, i64 }, ptr %ss.mark.34
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.121)  ; secondary stack master left
  ; [sparrow-templates.adb:517:7]
  ; FOR Last IN  ... LOOP
  ; -- storage for loop parameter Last
  ; -- compute range bounds
  %t122 = add i32 0, 1
  ; apply Length (function)
  %t124 = invoke i32 @sparrow__strings__length_s4131204560(ptr %names_s12257)
          to label %L1000 unwind label %L934
L1000:
  ; -- loop.entry: no iteration at all if the range is null
  %Last.range.null = icmp sgt i32 %t122, %t124
  br i1 %Last.range.null, label %L1004, label %L1001, !prof !5  ; -> loop.exit / loop.init
L1001:
  store i32 %t122, ptr %last_s12259
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1002
L1002:
  %t127 = load i32, ptr %last_s12259
  %ss.mark.entry.129 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.129, ptr %ss.mark.128
  ; [sparrow-templates.adb:518:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Element (function)
  %t131 = load i32, ptr %last_s12259
  %t134 = icmp sge i32 %t131, 1
  %t135 = icmp sle i32 %t131, 2147483647
  %t136 = and i1 %t134, %t135
  br i1 %t136, label %L1007, label %L1006, !prof !1
L1006:
  %t137 = ptrtoint ptr @__exc.constraint_error to i64
  %t138 = inttoptr i64 %t137 to ptr
  store ptr %t138, ptr @__current_exception  ; bound check
  %t139 = load ptr, ptr @__pending_detail
  store ptr %t139, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1007:
  %t140 = invoke i8 @sparrow__strings__element_s3832266087(ptr %names_s12257, i32 %t131)
          to label %L1008 unwind label %L934
L1008:
  %t142 = icmp eq i8 %t140, 0
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L1009, label %L1010  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1009:
  ; [sparrow-templates.adb:519:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.146 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.146, ptr %ss.mark.145
  ; [sparrow-templates.adb:520:16]
  ; CONST File_Name : {ptr, ptr}
  ; apply Slice (function)
  %t148 = load i32, ptr %first_s12258
  %t149 = load i32, ptr %last_s12259
  %t150 = add i32 0, 1
  %t152 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t149, i32 %t150)
  %t153 = extractvalue {i32, i1} %t152, 0
  %t154 = extractvalue {i32, i1} %t152, 1
  br i1 %t154, label %L1011, label %L1012, !prof !0
L1011:
  %t155 = ptrtoint ptr @__exc.constraint_error to i64
  %t156 = inttoptr i64 %t155 to ptr
  store ptr %t156, ptr @__current_exception  ; arithmetic overflow
  %t157 = load ptr, ptr @__pending_detail
  store ptr %t157, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1012:
  %t158 = invoke {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr %names_s12257, i32 %t148, i32 %t153)
          to label %L1013 unwind label %L934
L1013:
  store {ptr, ptr} %t158, ptr %file_name_s12260  ; the object IS the result
  ; [sparrow-templates.adb:521:16]
  ; VAR Source : {ptr, ptr}
  store {ptr, ptr} zeroinitializer, ptr %source_s12261  ; default null
  ; [sparrow-templates.adb:522:16]
  ; VAR Read : i8
  ; [sparrow-templates.adb:523:16]
  ; VAR Valid : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12263
  ; [sparrow-templates.adb:525:16]
  ; ASSIGN First :=
  %t160 = load i32, ptr %last_s12259
  %t161 = add i32 0, 1
  %t163 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t160, i32 %t161)
  %t164 = extractvalue {i32, i1} %t163, 0
  %t165 = extractvalue {i32, i1} %t163, 1
  br i1 %t165, label %L1014, label %L1015, !prof !0
L1014:
  %t166 = ptrtoint ptr @__exc.constraint_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; arithmetic overflow
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1015:
  %t172 = icmp sge i32 %t164, 1
  %t173 = icmp sle i32 %t164, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L1017, label %L1016, !prof !1
L1016:
  %t175 = ptrtoint ptr @__exc.constraint_error to i64
  %t176 = inttoptr i64 %t175 to ptr
  store ptr %t176, ptr @__current_exception  ; bound check
  %t177 = load ptr, ptr @__pending_detail
  store ptr %t177, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1017:
  store i32 %t164, ptr %first_s12258  ; assignment
  ; [sparrow-templates.adb:526:16]
  ; IF statement
  ; -- evaluate condition
  %t179 = load {ptr, ptr}, ptr %file_name_s12260
  %a.bounds = extractvalue {ptr, ptr} %t179, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t185 = sext i32 %a1.first to i64
  %t186 = sext i32 %a1.last to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t192 = load {ptr, ptr}, ptr %extension_s12256
  %a.bounds.193 = extractvalue {ptr, ptr} %t192, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t198 = sext i32 %a1.first.195 to i64
  %t199 = sext i32 %a1.last.197 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = icmp sgt i64 %t190, %t203
  %t205 = zext i1 %t204 to i8
  %t206 = icmp ne i8 %t205, 0
  br label %Landthen_check1021
Landthen_check1021:
  br i1 %t206, label %Landthen_right1019, label %Landthen_done1020
Landthen_right1019:
  ; apply File_Name (symbol)
  %t207 = load {ptr, ptr}, ptr %file_name_s12260
  %a.data = extractvalue {ptr, ptr} %t207, 0
  %a.bounds.209 = extractvalue {ptr, ptr} %t207, 1
  %a1.first.addr.210 = getelementptr inbounds i32, ptr %a.bounds.209, i32 0
  %a1.first.211 = load i32, ptr %a1.first.addr.210
  %a1.last.addr.212 = getelementptr inbounds i32, ptr %a.bounds.209, i32 1
  %a1.last.213 = load i32, ptr %a1.last.addr.212
  %t215 = load {ptr, ptr}, ptr %file_name_s12260
  %a.bounds.216 = extractvalue {ptr, ptr} %t215, 1
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.216, i32 1
  %a1.last.218 = load i32, ptr %a1.last.addr.217
  %t220 = load {ptr, ptr}, ptr %extension_s12256
  %a.bounds.221 = extractvalue {ptr, ptr} %t220, 1
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.223 = load i32, ptr %a1.first.addr.222
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.225 = load i32, ptr %a1.last.addr.224
  %t226 = sext i32 %a1.first.223 to i64
  %t227 = sext i32 %a1.last.225 to i64
  %t228 = sub i64 %t227, %t226
  %t229 = add i64 %t228, 1
  %t230 = icmp sgt i64 %t226, %t227
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t233 = sext i32 %a1.last.218 to i64
  %t234 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t233, i64 %t231)
  %t235 = extractvalue {i64, i1} %t234, 0
  %t236 = extractvalue {i64, i1} %t234, 1
  br i1 %t236, label %L1022, label %L1023, !prof !0
L1022:
  %t237 = ptrtoint ptr @__exc.constraint_error to i64
  %t238 = inttoptr i64 %t237 to ptr
  store ptr %t238, ptr @__current_exception  ; arithmetic overflow
  %t239 = load ptr, ptr @__pending_detail
  store ptr %t239, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1023:
  %t240 = add i32 0, 1
  %t242 = sext i32 %t240 to i64
  %t243 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t235, i64 %t242)
  %t244 = extractvalue {i64, i1} %t243, 0
  %t245 = extractvalue {i64, i1} %t243, 1
  br i1 %t245, label %L1024, label %L1025, !prof !0
L1024:
  %t246 = ptrtoint ptr @__exc.constraint_error to i64
  %t247 = inttoptr i64 %t246 to ptr
  store ptr %t247, ptr @__current_exception  ; arithmetic overflow
  %t248 = load ptr, ptr @__pending_detail
  store ptr %t248, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1025:
  %t250 = load {ptr, ptr}, ptr %file_name_s12260
  %a.bounds.251 = extractvalue {ptr, ptr} %t250, 1
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.251, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = trunc i64 %t244 to i32
  %t255 = icmp slt i32 %t254, %a1.first.211
  %t256 = icmp sgt i32 %t254, %a1.last.213
  %t257 = or i1 %t255, %t256
  %t258 = icmp slt i32 %a1.last.253, %a1.first.211
  %t259 = or i1 %t257, %t258
  %t260 = icmp sgt i32 %a1.last.253, %a1.last.213
  %t261 = or i1 %t259, %t260
  %t262 = icmp sle i32 %t254, %a1.last.253
  %t263 = and i1 %t261, %t262
  br i1 %t263, label %L1026, label %L1027, !prof !0
L1026:
  %t264 = ptrtoint ptr @__exc.constraint_error to i64
  %t265 = inttoptr i64 %t264 to ptr
  store ptr %t265, ptr @__current_exception  ; slice bound outside array
  %t266 = load ptr, ptr @__pending_detail
  store ptr %t266, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1027:
  %t267 = sub i32 %t254, %a1.first.211
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t267  ; &A (slice'FIRST)
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t254, ptr %a1.first.addr.270
  %a1.last.addr.271 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.253, ptr %a1.last.addr.271
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t274 = load {ptr, ptr}, ptr %extension_s12256
  %a.bounds.275 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.276 = getelementptr inbounds i32, ptr %a.bounds.275, i32 0
  %a1.first.277 = load i32, ptr %a1.first.addr.276
  %a1.last.addr.278 = getelementptr inbounds i32, ptr %a.bounds.275, i32 1
  %a1.last.279 = load i32, ptr %a1.last.addr.278
  %t280 = sext i32 %a1.first.277 to i64
  %t281 = sext i32 %a1.last.279 to i64
  %t282 = sub i64 %t281, %t280
  %t283 = add i64 %t282, 1
  %t284 = icmp sgt i64 %t280, %t281
  %t285 = select i1 %t284, i64 0, i64 %t283
  %a.bounds.286 = extractvalue {ptr, ptr} %t274, 1
  %a1.first.addr.287 = getelementptr inbounds i32, ptr %a.bounds.286, i32 0
  %a1.first.288 = load i32, ptr %a1.first.addr.287
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.286, i32 1
  %a1.last.290 = load i32, ptr %a1.last.addr.289
  %t291 = sext i32 %a1.first.288 to i64
  %t292 = sext i32 %a1.last.290 to i64
  %t293 = sub i64 %t292, %t291
  %t294 = add i64 %t293, 1
  %t295 = icmp sgt i64 %t291, %t292
  %t296 = select i1 %t295, i64 0, i64 %t294
  %t297 = icmp eq i64 %t285, %t296
  %a.data.298 = extractvalue {ptr, ptr} %fat, 0
  %a.data.299 = extractvalue {ptr, ptr} %t274, 0
  %t300 = icmp eq i64 %t285, 0
  %t301 = icmp eq i64 %t296, 0
  %t302 = and i1 %t300, %t301
  store i1 %t297, ptr %t303
  br i1 %t297, label %L1028, label %L1029
L1028:
  %t304 = invoke i32 @memcmp (ptr %a.data.298, ptr %a.data.299, i64 %t285)
          to label %L1030 unwind label %L934
L1030:
  %t305 = icmp eq i32 %t304, 0
  store i1 %t305, ptr %t303
  br label %L1029
L1029:
  %t306 = load i1, ptr %t303
  %t307 = or i1 %t302, %t306
  %t308 = zext i1 %t307 to i8
  %t309 = icmp ne i8 %t308, 0
  br label %Landthen_merge1031
Landthen_merge1031:
  br label %Landthen_done1020
Landthen_done1020:
  %t310 = phi i1 [ false, %Landthen_check1021 ], [ %t309, %Landthen_merge1031 ]
  %t311 = zext i1 %t310 to i8
  %t312 = icmp ne i8 %t311, 0
  br i1 %t312, label %L1032, label %L1033  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1032:
  ; [sparrow-templates.adb:529:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.314 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.314, ptr %ss.mark.313
  ; [sparrow-templates.adb:530:22]
  ; CONST Name : {ptr, ptr}
  ; apply File_Name (symbol)
  %t315 = load {ptr, ptr}, ptr %file_name_s12260
  %a.data.316 = extractvalue {ptr, ptr} %t315, 0
  %a.bounds.317 = extractvalue {ptr, ptr} %t315, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %t323 = load {ptr, ptr}, ptr %file_name_s12260
  %a.bounds.324 = extractvalue {ptr, ptr} %t323, 1
  %a1.first.addr.325 = getelementptr inbounds i32, ptr %a.bounds.324, i32 0
  %a1.first.326 = load i32, ptr %a1.first.addr.325
  %t328 = load {ptr, ptr}, ptr %file_name_s12260
  %a.bounds.329 = extractvalue {ptr, ptr} %t328, 1
  %a1.last.addr.330 = getelementptr inbounds i32, ptr %a.bounds.329, i32 1
  %a1.last.331 = load i32, ptr %a1.last.addr.330
  %t333 = load {ptr, ptr}, ptr %extension_s12256
  %a.bounds.334 = extractvalue {ptr, ptr} %t333, 1
  %a1.first.addr.335 = getelementptr inbounds i32, ptr %a.bounds.334, i32 0
  %a1.first.336 = load i32, ptr %a1.first.addr.335
  %a1.last.addr.337 = getelementptr inbounds i32, ptr %a.bounds.334, i32 1
  %a1.last.338 = load i32, ptr %a1.last.addr.337
  %t339 = sext i32 %a1.first.336 to i64
  %t340 = sext i32 %a1.last.338 to i64
  %t341 = sub i64 %t340, %t339
  %t342 = add i64 %t341, 1
  %t343 = icmp sgt i64 %t339, %t340
  %t344 = select i1 %t343, i64 0, i64 %t342
  %t346 = sext i32 %a1.last.331 to i64
  %t347 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t346, i64 %t344)
  %t348 = extractvalue {i64, i1} %t347, 0
  %t349 = extractvalue {i64, i1} %t347, 1
  br i1 %t349, label %L1034, label %L1035, !prof !0
L1034:
  %t350 = ptrtoint ptr @__exc.constraint_error to i64
  %t351 = inttoptr i64 %t350 to ptr
  store ptr %t351, ptr @__current_exception  ; arithmetic overflow
  %t352 = load ptr, ptr @__pending_detail
  store ptr %t352, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1035:
  %t353 = trunc i64 %t348 to i32
  %t354 = icmp slt i32 %a1.first.326, %a1.first.319
  %t355 = icmp sgt i32 %a1.first.326, %a1.last.321
  %t356 = or i1 %t354, %t355
  %t357 = icmp slt i32 %t353, %a1.first.319
  %t358 = or i1 %t356, %t357
  %t359 = icmp sgt i32 %t353, %a1.last.321
  %t360 = or i1 %t358, %t359
  %t361 = icmp sle i32 %a1.first.326, %t353
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L1036, label %L1037, !prof !0
L1036:
  %t363 = ptrtoint ptr @__exc.constraint_error to i64
  %t364 = inttoptr i64 %t363 to ptr
  store ptr %t364, ptr @__current_exception  ; slice bound outside array
  %t365 = load ptr, ptr @__pending_detail
  store ptr %t365, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1037:
  %t366 = sub i32 %a1.first.326, %a1.first.319
  %slice.data.367 = getelementptr inbounds [1 x i8], ptr %a.data.316, i32 %t366  ; &A (slice'FIRST)
  %a1.first.addr.369 = getelementptr inbounds i32, ptr %a.bounds.slot.368, i32 0
  store i32 %a1.first.326, ptr %a1.first.addr.369
  %a1.last.addr.370 = getelementptr inbounds i32, ptr %a.bounds.slot.368, i32 1
  store i32 %t353, ptr %a1.last.addr.370
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %slice.data.367, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr %a.bounds.slot.368, 1
  %a.data.373 = extractvalue {ptr, ptr} %fat.372, 0
  %a.bounds.374 = extractvalue {ptr, ptr} %fat.372, 1
  %a1.first.addr.375 = getelementptr inbounds i32, ptr %a.bounds.374, i32 0
  %a1.first.376 = load i32, ptr %a1.first.addr.375
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.374, i32 1
  %a1.last.378 = load i32, ptr %a1.last.addr.377
  %t379 = sext i32 %a1.first.376 to i64
  %t380 = sext i32 %a1.last.378 to i64
  %t381 = sub i64 %t380, %t379
  %t382 = add i64 %t381, 1
  %t383 = icmp sgt i64 %t379, %t380
  %t384 = select i1 %t383, i64 0, i64 %t382
  %stack.now.385 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.386 = ptrtoint ptr %stack.now.385 to i64
  %frame.reaches = sub i64 %stack.now.addr.386, %t384  ; where this frame reaches
  %stack.floor.388 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.389 = icmp ugt i64 %frame.reaches, %stack.floor.388
  br i1 %stack.fits.389, label %L1039, label %L1038, !prof !1  ; stack extent probe
L1038:
  invoke void @__ada_stack_check(i64 %t384)  ; storage exhaustion check
          to label %L1040 unwind label %L934
L1040:
  br label %L1039
L1039:
  %t390 = alloca i8, i64 %t384, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t390)
  call void @llvm.memcpy.p0.p0.i64(ptr %t390, ptr %a.data.373, i64 %t384, i1 false)
  %a1.first.addr.392 = getelementptr inbounds i32, ptr %a.bounds.slot.391, i32 0
  store i32 %a1.first.376, ptr %a1.first.addr.392
  %a1.last.addr.393 = getelementptr inbounds i32, ptr %a.bounds.slot.391, i32 1
  store i32 %a1.last.378, ptr %a1.last.addr.393
  %fat.data.394 = insertvalue {ptr, ptr} undef, ptr %t390, 0
  %fat.395 = insertvalue {ptr, ptr} %fat.data.394, ptr %a.bounds.slot.391, 1
  store {ptr, ptr} %fat.395, ptr %name_s12264
  ; [sparrow-templates.adb:532:22]
  ; CALL Read_File
  ; apply Read_File (procedure)
  ; apply Compose (function)
  %t396 = load {ptr, ptr}, ptr %directory_s12253
  %t397 = load {ptr, ptr}, ptr %file_name_s12260
  %t398 = invoke {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr} %t396, {ptr, ptr} %t397)
          to label %L1041 unwind label %L934
L1041:
  %t401 = load {ptr, ptr}, ptr %source_s12261
  store {ptr, ptr} %t401, ptr %t400  ; copy-in
  %t404 = load i8, ptr %read_s12262
  store i8 %t404, ptr %t403  ; copy-in
  invoke void @sparrow__templates__read_file_s3353847186({ptr, ptr} %t398, ptr %t400, ptr %t403)
          to label %L1042 unwind label %L934
L1042:
  %t405 = load {ptr, ptr}, ptr %t400  ; copy-out
  store {ptr, ptr} %t405, ptr %source_s12261  ; OUT param copy-back
  %t406 = load i8, ptr %t403  ; copy-out
  %t409 = sext i8 %t406 to i32
  %t410 = icmp sge i32 %t409, 0
  %t411 = icmp sle i32 %t409, 1
  %t412 = and i1 %t410, %t411
  br i1 %t412, label %L1044, label %L1043, !prof !1
L1043:
  %t413 = ptrtoint ptr @__exc.constraint_error to i64
  %t414 = inttoptr i64 %t413 to ptr
  store ptr %t414, ptr @__current_exception  ; bound check
  %t415 = load ptr, ptr @__pending_detail
  store ptr %t415, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1044:
  store i8 %t406, ptr %read_s12262  ; OUT param copy-back
  ; [sparrow-templates.adb:533:22]
  ; IF statement
  ; -- evaluate condition
  %t416 = load i8, ptr %read_s12262
  %t417 = icmp ne i8 %t416, 0
  br label %Landthen_check1048
Landthen_check1048:
  br i1 %t417, label %Landthen_right1046, label %Landthen_done1047
Landthen_right1046:
  ; apply Valid_Utf8 (function)
  %t418 = load {ptr, ptr}, ptr %name_s12264
  %t419 = invoke i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %t418)
          to label %L1049 unwind label %L934
L1049:
  %t420 = icmp ne i8 %t419, 0
  br label %Landthen_merge1050
Landthen_merge1050:
  br label %Landthen_done1047
Landthen_done1047:
  %t421 = phi i1 [ false, %Landthen_check1048 ], [ %t420, %Landthen_merge1050 ]
  %t422 = zext i1 %t421 to i8
  %t423 = icmp ne i8 %t422, 0
  br i1 %t423, label %L1051, label %L1052  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1051:
  ; [sparrow-templates.adb:534:25]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_UTF8 (function)
  %t425 = load {ptr, ptr}, ptr %name_s12264
  %t426 = invoke {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr} %t425)
          to label %L1053 unwind label %L934
L1053:
  %t427 = load {ptr, ptr}, ptr %source_s12261
  %a.data.429 = extractvalue {ptr, ptr} %t427, 0
  %t430 = icmp eq ptr %a.data.429, null
  br i1 %t430, label %L1054, label %L1055, !prof !0
L1054:
  %t431 = ptrtoint ptr @__exc.constraint_error to i64
  %t432 = inttoptr i64 %t431 to ptr
  store ptr %t432, ptr @__current_exception  ; access check (null dereference)
  %t433 = load ptr, ptr @__pending_detail
  store ptr %t433, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1055:
  %t436 = load i8, ptr %valid_s12263
  store i8 %t436, ptr %t435  ; copy-in
  invoke void @sparrow__templates__add_s4285930691(ptr %this_s12252, {ptr, ptr} %t426, {ptr, ptr} %t427, ptr %t435)
          to label %L1056 unwind label %L934
L1056:
  %t437 = load i8, ptr %t435  ; copy-out
  %t440 = sext i8 %t437 to i32
  %t441 = icmp sge i32 %t440, 0
  %t442 = icmp sle i32 %t440, 1
  %t443 = and i1 %t441, %t442
  br i1 %t443, label %L1058, label %L1057, !prof !1
L1057:
  %t444 = ptrtoint ptr @__exc.constraint_error to i64
  %t445 = inttoptr i64 %t444 to ptr
  store ptr %t445, ptr @__current_exception  ; bound check
  %t446 = load ptr, ptr @__pending_detail
  store ptr %t446, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1058:
  store i8 %t437, ptr %valid_s12263  ; OUT param copy-back
  br label %L1045
L1052:
  br label %L1045
  ; -- END IF
L1045:
  ; [sparrow-templates.adb:536:22]
  ; CALL Free
  ; apply Free (procedure)
  %t449 = load {ptr, ptr}, ptr %source_s12261
  store {ptr, ptr} %t449, ptr %t448  ; copy-in
  invoke void @sparrow__buffers__free_s2370060905(ptr %t448)
          to label %L1059 unwind label %L934
L1059:
  %t450 = load {ptr, ptr}, ptr %t448  ; copy-out
  store {ptr, ptr} %t450, ptr %source_s12261  ; OUT param copy-back
  ; [sparrow-templates.adb:537:22]
  ; IF statement
  ; -- evaluate condition
  %t451 = load i8, ptr %valid_s12263
  %t452 = icmp ne i8 %t451, 0
  br i1 %t452, label %L1061, label %L1062  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1061:
  ; [sparrow-templates.adb:538:25]
  ; ASSIGN Loaded :=
  %t453 = load i32, ptr %loaded_s12254
  %t454 = add i32 0, 1
  %t456 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t453, i32 %t454)
  %t457 = extractvalue {i32, i1} %t456, 0
  %t458 = extractvalue {i32, i1} %t456, 1
  br i1 %t458, label %L1063, label %L1064, !prof !0
L1063:
  %t459 = ptrtoint ptr @__exc.constraint_error to i64
  %t460 = inttoptr i64 %t459 to ptr
  store ptr %t460, ptr @__current_exception  ; arithmetic overflow
  %t461 = load ptr, ptr @__pending_detail
  store ptr %t461, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1064:
  %t465 = icmp sge i32 %t457, 0
  %t466 = icmp sle i32 %t457, 2147483647
  %t467 = and i1 %t465, %t466
  br i1 %t467, label %L1066, label %L1065, !prof !1
L1065:
  %t468 = ptrtoint ptr @__exc.constraint_error to i64
  %t469 = inttoptr i64 %t468 to ptr
  store ptr %t469, ptr @__current_exception  ; bound check
  %t470 = load ptr, ptr @__pending_detail
  store ptr %t470, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1066:
  store i32 %t457, ptr %loaded_s12254  ; assignment
  br label %L1060
L1062:
  ; -- ELSE branch
  ; [sparrow-templates.adb:540:25]
  ; ASSIGN Failed :=
  %t471 = load i32, ptr %failed_s12255
  %t472 = add i32 0, 1
  %t474 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t471, i32 %t472)
  %t475 = extractvalue {i32, i1} %t474, 0
  %t476 = extractvalue {i32, i1} %t474, 1
  br i1 %t476, label %L1067, label %L1068, !prof !0
L1067:
  %t477 = ptrtoint ptr @__exc.constraint_error to i64
  %t478 = inttoptr i64 %t477 to ptr
  store ptr %t478, ptr @__current_exception  ; arithmetic overflow
  %t479 = load ptr, ptr @__pending_detail
  store ptr %t479, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1068:
  %t483 = icmp sge i32 %t475, 0
  %t484 = icmp sle i32 %t475, 2147483647
  %t485 = and i1 %t483, %t484
  br i1 %t485, label %L1070, label %L1069, !prof !1
L1069:
  %t486 = ptrtoint ptr @__exc.constraint_error to i64
  %t487 = inttoptr i64 %t486 to ptr
  store ptr %t487, ptr @__current_exception  ; bound check
  %t488 = load ptr, ptr @__pending_detail
  store ptr %t488, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L933
L1070:
  store i32 %t475, ptr %failed_s12255  ; assignment
  br label %L1060
  ; -- END IF
L1060:
  %ss.mark.held.489 = load { ptr, i64, i64 }, ptr %ss.mark.313
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.489)  ; secondary stack master left
  br label %L1018
L1033:
  br label %L1018
  ; -- END IF
L1018:
  %ss.mark.held.490 = load { ptr, i64, i64 }, ptr %ss.mark.145
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.490)  ; secondary stack master left
  br label %L1005
L1010:
  br label %L1005
  ; -- END IF
L1005:
  %ss.mark.held.491 = load { ptr, i64, i64 }, ptr %ss.mark.128
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.491)  ; secondary stack master left
  br label %L1003
L1003:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Last.at.last = icmp eq i32 %t127, %t124
  br i1 %Last.at.last, label %L1004, label %L1071  ; -> loop.exit / loop.inc
L1071:
  %t493 = add nsw i32 %t127, 1
  store i32 %t493, ptr %last_s12259
  br label %L1002
L1004:
  br label %L1072
L934:
  %t494 = landingpad { ptr, i32 }
          cleanup
  br label %L933
L932:
  %t495 = call i64 @__ada_current_exception()
  %t496 = load ptr, ptr @__reported_detail
  %t497 = call ptr @__ada_master_current()
  store ptr %t497, ptr %t498
  br label %L1073
L1075:
  %t499 = load ptr, ptr %t498
  call void @__ada_master_unwind(ptr %t499)
  br label %L1074
L1073:
  br label %L1077
L1077:
  %t500 = load i32, ptr %t7
  switch i32 %t500, label %L1078 [ i32 1, label %L1079 ]
L1079:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %names_s12257)
          to label %L1080 unwind label %L1076
L1080:
  br label %L1077
L1076:
  %t503 = landingpad { ptr, i32 }
          cleanup
  br label %L1075
L1074:
  store i8 1, ptr @__finalize_failed
  br label %L1077
L1078:
  %t504 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t505 = icmp ne i8 %t504, 0
  br i1 %t505, label %L1081, label %L1082, !prof !0
L1081:
  br label %L1083
L1083:
  %t506 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t506)  ; a Finalize propagated an exception
  unreachable
L1082:
  store ptr %t496, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t495)  ; propagates after finalization
  unreachable
L1072:
  %t507 = call ptr @__ada_master_current()
  store ptr %t507, ptr %t508
  br label %L1084
L1086:
  %t509 = load ptr, ptr %t508
  call void @__ada_master_unwind(ptr %t509)
  br label %L1085
L1084:
  br label %L1088
L1088:
  %t510 = load i32, ptr %t7
  switch i32 %t510, label %L1089 [ i32 1, label %L1090 ]
L1090:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %names_s12257)
          to label %L1091 unwind label %L1087
L1091:
  br label %L1088
L1087:
  %t513 = landingpad { ptr, i32 }
          cleanup
  br label %L1086
L1085:
  store i8 1, ptr @__finalize_failed
  br label %L1088
L1089:
  %t514 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t515 = icmp ne i8 %t514, 0
  br i1 %t515, label %L1092, label %L1093, !prof !0
L1092:
  br label %L1083  ; a Finalize propagated an exception
L1093:
  %ss.mark.held.516 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.516)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Contains
  ; [sparrow-templates.adb:549:4]
; ============================================================
define i8 @sparrow__templates__contains_s3867610991(ptr nonnull readonly dereferenceable(20) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12266 = alloca {ptr, ptr}
  %this_s12265 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12266
  ; [sparrow-templates.adb:549:99]
  ; RETURN from Contains
  ; apply Find (function)
  ; apply Str (type conversion)
  %t6 = load {ptr, ptr}, ptr %name_s12266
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
  br i1 %t22, label %L1096, label %L1097, !prof !0
L1096:
  br label %L1098
L1098:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; array bound outside target index subtype
  unreachable
L1097:
  %t24 = call ptr @sparrow__templates__find_s2478724661(ptr %this_s12265, {ptr, ptr} %t6)
  %t25 = inttoptr i64 0 to ptr
  %t26 = icmp ne ptr %t24, %t25
  %t27 = zext i1 %t26 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t27
}


; ============================================================
; PROCEDURE Render
  ; [sparrow-templates.adb:551:4]
; ============================================================
define void @sparrow__templates__render_s4139482953(ptr nonnull readonly dereferenceable(20) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(76) %p2, ptr nonnull noalias dereferenceable(21) %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4) {
entry:
  %name_s12268 = alloca {ptr, ptr}
  %item_s12272 = alloca ptr, align 8
  %stack_s12273 = alloca [256 x i32]
  %t26 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1100, label %L1099, !prof !1  ; stack extent probe
L1099:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1100
L1100:
  %this_s12267 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12268
  %data_s12269 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %into_s12270 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %found_s12271 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-templates.adb:558:7]
  ; CONST Item : ptr
  ; apply Find (function)
  %t6 = load {ptr, ptr}, ptr %name_s12268
  %t7 = call ptr @sparrow__templates__find_s2478724661(ptr %this_s12267, {ptr, ptr} %t6)
  store ptr %t7, ptr %item_s12272
  ; [sparrow-templates.adb:559:7]
  ; VAR Stack : ptr
  %t10 = getelementptr i8, ptr %data_s12269, i64 8  ; field
  %t11 = load i32, ptr %t10  ; .Top
  %t12 = getelementptr i32, ptr %stack_s12273, i32 0
  store i32 %t11, ptr %t12
  %agg.fill.addr = getelementptr inbounds i32, ptr %stack_s12273, i64 1  ; &aggregate component 1
  call void @llvm.memset.p0.i64(ptr %agg.fill.addr, i8 0, i64 1020, i1 false)  ; aggregate components 1 .. 255
  ; [sparrow-templates.adb:561:7]
  ; ASSIGN Found :=
  %t14 = load ptr, ptr %item_s12272
  %t15 = inttoptr i64 0 to ptr
  %t16 = icmp ne ptr %t14, %t15
  %t17 = zext i1 %t16 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t17, ptr %found_s12271  ; assignment
  ; [sparrow-templates.adb:562:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i8, ptr %found_s12271, !range !8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L1102, label %L1103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1102:
  ; [sparrow-templates.adb:563:10]
  ; CALL Render_Template
  ; apply Render_Template (procedure)
  %t21 = load ptr, ptr %item_s12272
  %t23 = icmp eq ptr %t21, null
  br i1 %t23, label %L1104, label %L1105, !prof !0
L1104:
  br label %L1106
L1106:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L1105:
  ; apply To_View (function)
  %t25 = ptrtoint ptr %this_s12267 to i64  ; 'ADDRESS
  store i64 %t25, ptr %t26  ; UC src
  %t27 = load ptr, ptr %t26  ; UC dst
  %t30 = add i32 0, 1
  %t33 = icmp sge i32 %t30, 1
  %t34 = icmp sle i32 %t30, 2147483647
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L1108, label %L1107, !prof !1
L1107:
  br label %L1106  ; bound check
L1108:
  %t37 = add i32 0, 0
  %t40 = icmp sge i32 %t37, 0
  %t41 = icmp sle i32 %t37, 2147483647
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L1110, label %L1109, !prof !1
L1109:
  br label %L1106  ; bound check
L1110:
  call void @sparrow__templates__render_template_s3253692187(ptr %t21, ptr %t27, ptr %data_s12269, ptr %stack_s12273, i32 %t30, ptr %into_s12270, i32 %t37)
  br label %L1101
L1103:
  br label %L1101
  ; -- END IF
L1101:
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-templates.adb:567:4]
; ============================================================
define void @sparrow__templates__free_s2378329564(ptr nonnull noalias dereferenceable(20) %p0) {
entry:
  %index_s12275 = alloca i32  ; loop parameter
  %t38 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1112, label %L1111, !prof !1  ; stack extent probe
L1111:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1112
L1112:
  %this_s12274 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-templates.adb:568:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t7 = getelementptr i8, ptr %this_s12274, i64 16  ; field
  %t8 = load i32, ptr %t7  ; .Total
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t8
  br i1 %Index.range.null, label %L1116, label %L1113, !prof !5  ; -> loop.exit / loop.init
L1113:
  store i32 %t5, ptr %index_s12275
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1114
L1114:
  %t11 = load i32, ptr %index_s12275
  ; [sparrow-templates.adb:569:10]
  ; CALL Free
  ; apply Free (procedure)
  %t13 = getelementptr i8, ptr %this_s12274, i64 0  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Items
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp eq ptr %a.data, null
  br i1 %t21, label %L1117, label %L1118, !prof !0
L1117:
  br label %L1119
L1119:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access check (null dereference)
  unreachable
L1118:
  %t23 = load i32, ptr %index_s12275
  %a.last = sext i32 %t23 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1120, label %L1121, !prof !0
L1120:
  br label %L1119  ; index check failed
L1121:
  %t33 = sext i32 %t23 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t37 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t39 = load {ptr, ptr}, ptr %t37
  store {ptr, ptr} %t39, ptr %t38  ; copy-in
  call void @sparrow__buffers__free_s2370060905(ptr %t38)
  %t40 = load {ptr, ptr}, ptr %t38  ; copy-out
  store {ptr, ptr} %t40, ptr %t37  ; OUT param copy-back
  ; [sparrow-templates.adb:570:10]
  ; CALL Free
  ; apply Free (procedure)
  %t42 = getelementptr i8, ptr %this_s12274, i64 0  ; field
  %t43 = load {ptr, ptr}, ptr %t42  ; .Items
  %a.data.44 = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp eq ptr %a.data.44, null
  br i1 %t50, label %L1122, label %L1123, !prof !0
L1122:
  br label %L1119  ; access check (null dereference)
L1123:
  %t51 = load i32, ptr %index_s12275
  %a.last.52 = sext i32 %t51 to i64
  %t53 = sext i32 %a1.first.47 to i64
  %t54 = sext i32 %a1.last.49 to i64
  %index.offset.55 = sub i64 %a.last.52, %t53  ; index - first
  %t56 = sub i64 %t54, %t53
  %t57 = add i64 %t56, 1
  %t58 = icmp slt i64 %t57, 1
  %index.room.59 = select i1 %t58, i64 0, i64 %t57  ; the elements
  %index.outside.60 = icmp uge i64 %index.offset.55, %index.room.59
  br i1 %index.outside.60, label %L1124, label %L1125, !prof !0
L1124:
  br label %L1119  ; index check failed
L1125:
  %t61 = sext i32 %t51 to i64
  %t62 = sext i32 %a1.first.47 to i64
  %elt.offset.63 = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr.64 = getelementptr inbounds [24 x i8], ptr %a.data.44, i64 %elt.offset.63  ; &A (I) (composite component)
  %t65 = getelementptr i8, ptr %a.elt.addr.64, i64 16  ; field
  %t66 = load ptr, ptr %t65  ; .Item
  %t67 = icmp eq ptr %t66, null
  br i1 %t67, label %L1126, label %L1127, !prof !0
L1126:
  br label %L1119  ; access check (null dereference)
L1127:
  call void @sparrow__templates__free_s3133166999(ptr %t66)
  ; [sparrow-templates.adb:571:10]
  ; CALL Free
  ; apply Free (procedure)
  %t69 = getelementptr i8, ptr %this_s12274, i64 0  ; field
  %t70 = load {ptr, ptr}, ptr %t69  ; .Items
  %a.data.71 = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %t77 = icmp eq ptr %a.data.71, null
  br i1 %t77, label %L1128, label %L1129, !prof !0
L1128:
  br label %L1119  ; access check (null dereference)
L1129:
  %t78 = load i32, ptr %index_s12275
  %a.last.79 = sext i32 %t78 to i64
  %t80 = sext i32 %a1.first.74 to i64
  %t81 = sext i32 %a1.last.76 to i64
  %index.offset.82 = sub i64 %a.last.79, %t80  ; index - first
  %t83 = sub i64 %t81, %t80
  %t84 = add i64 %t83, 1
  %t85 = icmp slt i64 %t84, 1
  %index.room.86 = select i1 %t85, i64 0, i64 %t84  ; the elements
  %index.outside.87 = icmp uge i64 %index.offset.82, %index.room.86
  br i1 %index.outside.87, label %L1130, label %L1131, !prof !0
L1130:
  br label %L1119  ; index check failed
L1131:
  %t88 = sext i32 %t78 to i64
  %t89 = sext i32 %a1.first.74 to i64
  %elt.offset.90 = sub nsw i64 %t88, %t89  ; index - A'FIRST
  %a.elt.addr.91 = getelementptr inbounds [24 x i8], ptr %a.data.71, i64 %elt.offset.90  ; &A (I) (composite component)
  %t92 = getelementptr i8, ptr %a.elt.addr.91, i64 16  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t93 = load ptr, ptr %t92
  %t94 = icmp eq ptr %t93, null
  br i1 %t94, label %L1132, label %L1133
L1133:
  %t95 = add i64 0, 40  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__template_access, ptr %t93, i64 %t95)
  br label %L1132
L1132:
  store ptr null, ptr %t92
  br label %L1115
L1115:
  %Index.at.last = icmp eq i32 %t11, %t8
  br i1 %Index.at.last, label %L1116, label %L1134  ; -> loop.exit / loop.inc
L1134:
  %t97 = add nsw i32 %t11, 1
  store i32 %t97, ptr %index_s12275
  br label %L1114
L1116:
  ; [sparrow-templates.adb:573:7]
  ; CALL Free
  ; apply Free (procedure)
  %t99 = getelementptr i8, ptr %this_s12274, i64 0  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t99
  %a.data.101 = extractvalue {ptr, ptr} %fat, 0
  %t102 = icmp eq ptr %a.data.101, null
  br i1 %t102, label %L1135, label %L1136
L1136:
  %a.bounds.103 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  %a1.first.105 = load i32, ptr %a1.first.addr.104
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  %a1.last.107 = load i32, ptr %a1.last.addr.106
  %t108 = sext i32 %a1.first.105 to i64
  %t109 = sext i32 %a1.last.107 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = icmp slt i64 %t113, 0
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = mul i64 %t115, 24  ; * element size
  %t117 = add i64 %t116, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__templates__named_template_list_access, ptr %a.bounds.103, i64 %t117)
  br label %L1135
L1135:
  store {ptr, ptr} zeroinitializer, ptr %t99
  ; [sparrow-templates.adb:574:7]
  ; ASSIGN .Total :=
  %t119 = getelementptr i8, ptr %this_s12274, i64 16  ; field
  %t120 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t120, ptr %t119  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__templates___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__templates__append_value_s3560443373.elab  ; Append_Value body elaborated
  store i1 true, ptr @sparrow__templates__compile_s3604467084.elab  ; Compile body elaborated
  store i1 true, ptr @sparrow__templates__error_position_s3188641714.elab  ; Error_Position body elaborated
  store i1 true, ptr @sparrow__templates__free_s3133166999.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__templates__append_html_escaped_s3049062459.elab  ; Append_Html_Escaped body elaborated
  store i1 true, ptr @sparrow__templates__render_template_s3253692187.elab  ; Render_Template body elaborated
  store i1 true, ptr @sparrow__templates__render_s3301559149.elab  ; Render body elaborated
  store i1 true, ptr @sparrow__templates__add_s4285930691.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__templates__load_directory_s3570350276.elab  ; Load_Directory body elaborated
  store i1 true, ptr @sparrow__templates__contains_s3867610991.elab  ; Contains body elaborated
  store i1 true, ptr @sparrow__templates__render_s4139482953.elab  ; Render body elaborated
  store i1 true, ptr @sparrow__templates__free_s2378329564.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__templates.elab  ; Templates body elaborated
  ret void
}


; String constants
@sparrow__templates.elab = linkonce_odr global i1 false
@sparrow__templates__kind_of_s3282852989.elab = linkonce_odr global i1 false
@sparrow__templates__item_count_s2814121982.elab = linkonce_odr global i1 false
@sparrow__templates__item_s3723910168.elab = linkonce_odr global i1 false
@sparrow__templates__append_value_s3560443373.elab = linkonce_odr global i1 false
@sparrow__templates__compile_s3604467084.elab = linkonce_odr global i1 false
@sparrow__templates__error_position_s3188641714.elab = linkonce_odr global i1 false
@sparrow__templates__render_s3301559149.elab = linkonce_odr global i1 false
@sparrow__templates__free_s3133166999.elab = linkonce_odr global i1 false
@sparrow__templates__add_s4285930691.elab = linkonce_odr global i1 false
@sparrow__templates__load_directory_s3570350276.elab = linkonce_odr global i1 false
@sparrow__templates__contains_s3867610991.elab = linkonce_odr global i1 false
@sparrow__templates__render_s4139482953.elab = linkonce_odr global i1 false
@sparrow__templates__free_s2378329564.elab = linkonce_odr global i1 false
@sparrow__templates__append_html_escaped_s3049062459.elab = linkonce_odr global i1 false
@sparrow__templates__add_operation_s3050956520.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__templates__operation_list_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__templates__operation_list_access
@sparrow__templates__is_blank_s3819386617.elab = linkonce_odr global i1 false
@refuse_s12158.elab = linkonce_odr global i1 false
@add_literal_s12160.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@.str1 = private unnamed_addr constant [2 x i8] c"{{", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [3 x i8] c"}}}", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [2 x i8] c"}}", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [5 x i8] c"&amp;", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [4 x i8] c"&lt;", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [4 x i8] c"&gt;", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [6 x i8] c"&quot;", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [5 x i8] c"&#39;", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__templates__resolve_s3543819985.elab = linkonce_odr global i1 false
@name_s12194.elab = linkonce_odr global i1 false
@.str10 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__templates__render_template_s3253692187.elab = linkonce_odr global i1 false
@sparrow__templates__find_s2478724661.elab = linkonce_odr global i1 false
@sparrow__templates__render_range_s3932101485.elab = linkonce_odr global i1 false
@.str12 = private unnamed_addr constant [4 x i8] c"true", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@__ada_pool.sparrow__templates__template_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__templates__template_access
@__ada_pool.sparrow__templates__named_template_list_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__templates__named_template_list_access
@sparrow__templates__read_file_s3353847186.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L1536, label %L1535, !prof !1  ; stack extent probe
L1535:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1536
L1536:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1538, label %L1537, !prof !1
L1537:
  br label %L1539
L1539:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1538:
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
define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1702
L1704:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1703
L1702:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1706 unwind label %L1705
L1706:
  br label %L1707
L1705:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1704
L1703:
  store i8 1, ptr @__finalize_failed
  br label %L1707
L1707:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

declare void @sparrow__buffers__free_s2370060905(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i8 0, i8 3}
