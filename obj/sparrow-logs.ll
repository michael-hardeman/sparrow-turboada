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
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare double @llvm.round.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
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

; RM 13.11(18/5): a collection is reclaimed when the master holding
; the declaration of its access type is left.  A pool counts the
; activations of that master, and the last one out returns the chunk
; chain -- a recursive master, or two tasks under one master, share
; the pool, and no activation frees storage another still holds.
define linkonce_odr void @__ada_pool_open(ptr %pool) nounwind {
entry:
  %active = getelementptr inbounds i8, ptr %pool, i64 548
  %shared = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded = icmp ne i8 %shared, 0
  br i1 %guarded, label %atomic, label %plain
plain:
  %count = load i32, ptr %active
  %more = add i32 %count, 1
  store i32 %more, ptr %active
  ret void
atomic:
  %entered = atomicrmw add ptr %active, i32 1 seq_cst
  ret void
}

define linkonce_odr void @__ada_pool_close(ptr %pool) nounwind {
entry:
  %active = getelementptr inbounds i8, ptr %pool, i64 548
  %shared = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded = icmp ne i8 %shared, 0
  br i1 %guarded, label %atomic, label %plain
plain:
  %count = load i32, ptr %active
  %less = sub i32 %count, 1
  store i32 %less, ptr %active
  br label %counted
atomic:
  %was = atomicrmw sub ptr %active, i32 1 seq_cst
  br label %counted
counted:
  %before = phi i32 [ %count, %plain ], [ %was, %atomic ]
  %last = icmp eq i32 %before, 1
  br i1 %last, label %reclaim, label %done
reclaim:
  %chain = getelementptr inbounds i8, ptr %pool, i64 528
  %first = load ptr, ptr %chain
  store ptr null, ptr %chain
  call void @llvm.memset.p0.i64(ptr %pool, i8 0, i64 512, i1 false)  ; the free lists went with the chunks
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  %big = load ptr, ptr %large
  store ptr null, ptr %large
  %bump = getelementptr inbounds i8, ptr %pool, i64 512
  store ptr null, ptr %bump
  %edge = getelementptr inbounds i8, ptr %pool, i64 520
  store ptr null, ptr %edge
  %plan = getelementptr inbounds i8, ptr %pool, i64 536
  store i64 0, ptr %plan
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  store i64 0, ptr %held  ; the reservation is whole again
  br label %walk
walk:
  %chunk = phi ptr [ %first, %reclaim ], [ %next, %drop ]
  %more = icmp ne ptr %chunk, null
  br i1 %more, label %drop, label %sweep
drop:
  %next = load ptr, ptr %chunk  ; chunk header: the chunk before it
  call void @free (ptr %chunk)
  br label %walk
sweep:
  %each = phi ptr [ %big, %walk ], [ %later, %shed ]
  %some = icmp ne ptr %each, null
  br i1 %some, label %shed, label %done
shed:
  %later = load ptr, ptr %each  ; the next large block
  call void @free (ptr %each)
  br label %sweep
done:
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
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__metrics__invalid_metric = linkonce_odr constant [31 x i8] c"SPARROW.METRICS.INVALID_METRIC\00"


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
declare void @sparrow__io__process__read_clock_s2277500266(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_clock_s2454131600(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_monotonic_s2768053516(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__sleep_s2768053516(i64)
declare {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__io__process__processor_count_s2162345698()
declare void @sparrow__io__process__prepare_networking_s4196202084(ptr nonnull dereferenceable(1))
declare void @sparrow__io__process__raise_descriptor_limit_s2701081346(ptr nonnull dereferenceable(4))
declare void @sparrow__io__process__log_s2428157781({ptr, ptr})
declare void @sparrow__io__process__write_error_s2428157781({ptr, ptr})
declare void @sparrow__io__process__stop_s2701081346(i32)
@sparrow__metrics__no_labels = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__metrics___26_s4100564902({ptr, ptr}, {ptr, ptr})
@sparrow__metrics__no_counter = external global ptr
declare i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__add_s3350884508(ptr nonnull readonly dereferenceable(4), i32)
declare i64 @sparrow__metrics__value_s2204764152(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__no_gauge = external global ptr
declare i32 @sparrow__metrics__new_gauge_s4070558539({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__set_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare void @sparrow__metrics__add_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare i64 @sparrow__metrics__value_s2719050921(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__latency_bounds = external global {ptr, ptr}
@sparrow__metrics__no_histogram = external global ptr
declare i64 @sparrow__metrics__new_histogram_s2386800926({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__observe_s2889034727(ptr nonnull readonly dereferenceable(8), double)
declare void @sparrow__metrics__observe_s3896845488(ptr nonnull readonly dereferenceable(8), i64)
declare i64 @sparrow__metrics__count_s3734066730(ptr nonnull readonly dereferenceable(8))
declare void @sparrow__metrics__write_text_s2642611327(ptr nonnull dereferenceable(21))
@sparrow__metrics__text_media_type = external global {ptr, ptr}
declare i64 @sparrow__times__to_seconds_s4180690285(i64)
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)
declare i192 @sparrow__times__rfc3339_s3411323312(i64)
declare void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i232 @sparrow__times__http_date_s3849867844(i64)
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

  ; [sparrow-logs.ads:24:4]
  ; [sparrow-logs.ads:96:4]
  ; CONST No_Fields : {ptr, ptr}
@sparrow__logs__no_fields.data = linkonce_odr constant [0 x i8] c""
@sparrow__logs__no_fields.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 0 }
@sparrow__logs__no_fields = linkonce_odr constant {ptr, ptr} { ptr @sparrow__logs__no_fields.data, ptr @sparrow__logs__no_fields.bounds }
  ; [sparrow-logs.ads:98:4]
  ; CONST Field_Start : i8
@sparrow__logs__field_start = global i8 0, align 2
  ; [sparrow-logs.ads:99:4]
  ; CONST Field_Middle : i8
@sparrow__logs__field_middle = global i8 0, align 2
  ; [sparrow-logs.adb:10:4]
  ; VAR Threshold_Now : i8
@sparrow__logs__threshold_now = global i8 0
  ; [sparrow-logs.adb:11:4]
  ; VAR Style_Now : i8
@sparrow__logs__style_now = global i8 0
  ; [sparrow-logs.adb:12:4]
  ; VAR Sink_Now : {ptr, ptr}
@sparrow__logs__sink_now = global {ptr, ptr} zeroinitializer, align 8

; ============================================================
; FUNCTION &
  ; [sparrow-logs.adb:14:4]
; ============================================================
define {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %left_s12137 = alloca {ptr, ptr}
  %right_s12138 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %left_s12137
  store {ptr, ptr} %p1, ptr %right_s12138
  ; [sparrow-logs.adb:14:65]
  ; RETURN from &
  ; apply Fields (type conversion)
  ; apply Str (type conversion)
  %t5 = load {ptr, ptr}, ptr %left_s12137
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sle i32 %a1.first, %a1.last
  %t14 = icmp slt i32 %a1.first, 1
  %t15 = icmp sgt i32 %a1.first, 2147483647
  %t16 = or i1 %t14, %t15  ; low bound outside index subtype
  %t17 = icmp slt i32 %a1.last, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18  ; high bound outside index subtype
  %t20 = or i1 %t16, %t19
  %t21 = and i1 %t13, %t20  ; non-null dim bound outside index subtype
  br i1 %t21, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; array bound outside target index subtype
  unreachable
L4:
  ; apply Str (type conversion)
  %t23 = load {ptr, ptr}, ptr %right_s12138
  %a.bounds.24 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t31 = icmp sle i32 %a1.first.26, %a1.last.28
  %t32 = icmp slt i32 %a1.first.26, 1
  %t33 = icmp sgt i32 %a1.first.26, 2147483647
  %t34 = or i1 %t32, %t33  ; low bound outside index subtype
  %t35 = icmp slt i32 %a1.last.28, 1
  %t36 = icmp sgt i32 %a1.last.28, 2147483647
  %t37 = or i1 %t35, %t36  ; high bound outside index subtype
  %t38 = or i1 %t34, %t37
  %t39 = and i1 %t31, %t38  ; non-null dim bound outside index subtype
  br i1 %t39, label %L6, label %L7, !prof !0
L6:
  br label %L5  ; array bound outside target index subtype
L7:
  %a.bounds.40 = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %a.data.51 = extractvalue {ptr, ptr} %t23, 0
  %t52 = sext i32 %a1.first.42 to i64
  %t53 = sext i32 %a1.last.44 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = sext i32 %a1.first.48 to i64
  %t59 = sext i32 %a1.last.50 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = add i64 %t57, %t63
  %t65 = icmp eq i64 %t57, 0
  %t66 = select i1 %t65, i32 %a1.first.48, i32 %a1.first.42  ; result low (null-left → right's low)
  %t67 = sext i32 %t66 to i64
  %t68 = add i64 %t67, %t64
  %t69 = sub i64 %t68, 1  ; low + total_len - 1
  %t70 = sext i32 %a1.last.50 to i64
  %t71 = select i1 %t65, i64 %t70, i64 %t69  ; result high (null-left → right's high)
  %t72 = icmp ne i64 %t64, 0
  %t74 = sext i32 2147483647 to i64
  %t75 = icmp sgt i64 %t71, %t74
  %t76 = and i1 %t75, %t72  ; upper-bound check (non-null result)
  br i1 %t76, label %L8, label %L9, !prof !0
L8:
  br label %L5  ; catenation result upper bound exceeds index subtype
L9:
  %a.block.bytes = add i64 %t64, 8  ; bounds and elements together
  %a.bounds.78 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.79 = getelementptr i8, ptr %a.bounds.78, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.79, ptr %a.data, i64 %t57, i1 false)
  %t80 = getelementptr i8, ptr %a.data.79, i64 %t57
  call void @llvm.memcpy.p0.p0.i64(ptr %t80, ptr %a.data.51, i64 %t63, i1 false)
  %t81 = trunc i64 %t71 to i32
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  store i32 %t66, ptr %a1.first.addr.82
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  store i32 %t81, ptr %a1.last.addr.83
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.79, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.78, 1
  %a.bounds.86 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t93 = icmp sle i32 %a1.first.88, %a1.last.90
  %t94 = icmp slt i32 %a1.first.88, 1
  %t95 = icmp sgt i32 %a1.first.88, 2147483647
  %t96 = or i1 %t94, %t95  ; low bound outside index subtype
  %t97 = icmp slt i32 %a1.last.90, 1
  %t98 = icmp sgt i32 %a1.last.90, 2147483647
  %t99 = or i1 %t97, %t98  ; high bound outside index subtype
  %t100 = or i1 %t96, %t99
  %t101 = and i1 %t93, %t100  ; non-null dim bound outside index subtype
  br i1 %t101, label %L10, label %L11, !prof !0
L10:
  br label %L5  ; array bound outside target index subtype
L11:
  %a.data.102 = extractvalue {ptr, ptr} %fat, 0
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
  %t114 = mul i64 %t113, 1
  %a.block.bytes.115 = add i64 %t114, 8  ; bounds and elements together
  %a.bounds.116 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.115)
  %a.data.117 = getelementptr i8, ptr %a.bounds.116, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.116, ptr %a.bounds.103, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.117, ptr %a.data.102, i64 %t114, i1 false)
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %a.data.117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr %a.bounds.116, 1
  ret {ptr, ptr} %fat.119
}


; ============================================================
; FUNCTION Clean
  ; [sparrow-logs.adb:16:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__clean_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12140 = alloca {ptr, ptr}
  %result_s12141 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %symbol__component_s12142 = alloca ptr  ; the component this iteration names
  %t29 = alloca i64  ; which component the iteration is at
  %t51 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12140
  ; [sparrow-logs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %text_s12140
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L15, label %L14, !prof !1  ; stack extent probe
L14:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L15
L15:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12141
  ; [sparrow-logs.adb:19:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t30 = load {ptr, ptr}, ptr %result_s12141
  %a.data.31 = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first.34 to i64
  %t38 = sext i32 %a1.last.36 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %Symbol.last = sub i64 %t42, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t42, 0
  br i1 %Symbol.none, label %L19, label %L16, !prof !5  ; -> loop.exit / loop.init
L16:
  store i64 0, ptr %t29
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L17
L17:
  %t47 = load i64, ptr %t29
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.31, i64 %t47  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12142  ; the component this iteration names
  ; [sparrow-logs.adb:20:10]
  ; IF statement
  ; -- evaluate condition
  %t50 = load ptr, ptr %symbol__component_s12142  ; renamed address
  %t49 = load i8, ptr %t50
  store i1 true, ptr %t51
  %t53 = icmp eq i8 %t49, 1
  %t54 = xor i1 %t53, 1
  %t55 = load i1, ptr %t51
  %t56 = and i1 %t55, %t54
  store i1 %t56, ptr %t51
  %t57 = load i1, ptr %t51
  br i1 %t57, label %L22, label %L21  ; try the next choice while none has matched
L22:
  %t59 = icmp eq i8 %t49, 2
  %t60 = xor i1 %t59, 1
  %t61 = load i1, ptr %t51
  %t62 = and i1 %t61, %t60
  store i1 %t62, ptr %t51
  br label %L21
L21:
  %t63 = load i1, ptr %t51
  %t64 = xor i1 %t63, 1
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L23, label %L24  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L23:
  ; [sparrow-logs.adb:21:13]
  ; ASSIGN Symbol :=
  %t67 = add i8 0, 63
  %t68 = load ptr, ptr %symbol__component_s12142  ; renamed address
  ; bound check omitted: the operands confine the value to Char
  store i8 %t67, ptr %t68  ; assignment
  br label %L20
L24:
  br label %L20
  ; -- END IF
L20:
  br label %L18
L18:
  %t69 = icmp eq i64 %t47, %Symbol.last
  br i1 %t69, label %L19, label %L25  ; -> loop.exit / loop.inc
L25:
  %t70 = add nsw i64 %t47, 1
  store i64 %t70, ptr %t29
  br label %L17
L19:
  ; [sparrow-logs.adb:24:7]
  ; RETURN from Clean
  %t71 = load {ptr, ptr}, ptr %result_s12141
  %a.data.72 = extractvalue {ptr, ptr} %t71, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %t71, 1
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
  %t84 = mul i64 %t83, 1
  %a.block.bytes = add i64 %t84, 8  ; bounds and elements together
  %a.bounds.86 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.87 = getelementptr i8, ptr %a.bounds.86, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.86, ptr %a.bounds.73, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.87, ptr %a.data.72, i64 %t84, i1 false)
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %a.data.87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.86, 1
  ret {ptr, ptr} %fat.89
}


; ============================================================
; FUNCTION Is_Clean
  ; [sparrow-logs.adb:27:4]
; ============================================================
define i8 @sparrow__logs__is_clean_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12145 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12374 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %t29 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12145
  ; [sparrow-logs.adb:28:7]
  ; RETURN from Is_Clean
  ; [sparrow-logs.adb:28:7]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-logs.adb:28:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12145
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
  br i1 %Symbol.none, label %L33, label %L30, !prof !5  ; -> loop.exit / loop.init
L30:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L31
L31:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12374  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12374  ; renamed address
  %t27 = load i8, ptr %t28
  store i1 true, ptr %t29
  %t31 = icmp eq i8 %t27, 1
  %t32 = xor i1 %t31, 1
  %t33 = load i1, ptr %t29
  %t34 = and i1 %t33, %t32
  store i1 %t34, ptr %t29
  %t35 = load i1, ptr %t29
  br i1 %t35, label %L35, label %L34  ; try the next choice while none has matched
L35:
  %t37 = icmp eq i8 %t27, 2
  %t38 = xor i1 %t37, 1
  %t39 = load i1, ptr %t29
  %t40 = and i1 %t39, %t38
  store i1 %t40, ptr %t29
  br label %L34
L34:
  %t41 = load i1, ptr %t29
  %t42 = xor i1 %t41, 1
  %t43 = xor i1 %t42, 1
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L36, label %L37  ; the predicate decides / the domain goes on
L37:
  br label %L29
L36:
  br label %L32
L32:
  %t46 = icmp eq i64 %t25, %Symbol.last
  br i1 %t46, label %L33, label %L38  ; -> loop.exit / loop.inc
L38:
  %t47 = add nsw i64 %t25, 1
  store i64 %t47, ptr %t7
  br label %L31
L33:
  br label %L28
  ; -- the predicate decided the value before the domain ran out
L29:
  store i8 0, ptr %t6
  br label %L28
L28:
  %t48 = load i8, ptr %t6
  ret i8 %t48
}


; ============================================================
; FUNCTION Make
  ; [sparrow-logs.adb:31:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__make_s4114847253({ptr, ptr} %p0, i8 %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12149 = alloca {ptr, ptr}
  %kind_s12150 = alloca i8
  %value_s12151 = alloca {ptr, ptr}
  %t19 = alloca i8
  %t34 = alloca i8
  %t43 = alloca i8
  %t140 = alloca i8
  %t155 = alloca i8
  %t164 = alloca i8
  store {ptr, ptr} %p0, ptr %name_s12149
  store i8 %p1, ptr %kind_s12150
  store {ptr, ptr} %p2, ptr %value_s12151
  ; [sparrow-logs.adb:32:7]
  ; RETURN from Make
  ; [sparrow-logs.adb:32:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Clean (function)
  %t5 = load {ptr, ptr}, ptr %name_s12149
  %t6 = call i8 @sparrow__logs__is_clean_s3862502820({ptr, ptr} %t5)
  %t7 = icmp ne i8 %t6, 0
  br label %Landthen_check44
Landthen_check44:
  br i1 %t7, label %Landthen_right42, label %Landthen_done43
Landthen_right42:
  ; apply Is_Clean (function)
  %t8 = load {ptr, ptr}, ptr %value_s12151
  %t9 = call i8 @sparrow__logs__is_clean_s3862502820({ptr, ptr} %t8)
  %t10 = icmp ne i8 %t9, 0
  br label %Landthen_merge45
Landthen_merge45:
  br label %Landthen_done43
Landthen_done43:
  %t11 = phi i1 [ false, %Landthen_check44 ], [ %t10, %Landthen_merge45 ]
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L46, label %L47  ; IF expression condition
L46:
  ; apply Fields (type conversion)
  %t15 = load {ptr, ptr}, ptr %name_s12149
  %t17 = load i8, ptr %kind_s12150
  %t18 = load {ptr, ptr}, ptr %value_s12151
  store i8 1, ptr %t19
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %a.data.33 = extractvalue {ptr, ptr} %t15, 0
  store i8 2, ptr %t34
  %fat.data.35 = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat.36 = insertvalue {ptr, ptr} %fat.data.35, ptr @.bnd2, 1
  %a.bounds.37 = extractvalue {ptr, ptr} %fat.36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %fat.36, 0
  store i8 %t17, ptr %t43
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr @.bnd3, 1
  %a.bounds.46 = extractvalue {ptr, ptr} %fat.45, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %a.data.51 = extractvalue {ptr, ptr} %fat.45, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %a.data.57 = extractvalue {ptr, ptr} %t18, 0
  %t58 = sext i32 %a1.first to i64
  %t59 = sext i32 %a1.last to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = sext i32 %a1.first.30 to i64
  %t65 = sext i32 %a1.last.32 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t70 = add i64 %t63, %t69
  %t71 = sext i32 %a1.first.39 to i64
  %t72 = sext i32 %a1.last.41 to i64
  %t73 = sub i64 %t72, %t71
  %t74 = add i64 %t73, 1
  %t75 = icmp sgt i64 %t71, %t72
  %t76 = select i1 %t75, i64 0, i64 %t74
  %t77 = add i64 %t70, %t76
  %t78 = sext i32 %a1.first.48 to i64
  %t79 = sext i32 %a1.last.50 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = add i64 %t77, %t83
  %t85 = sext i32 %a1.first.54 to i64
  %t86 = sext i32 %a1.last.56 to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t91 = add i64 %t84, %t90
  %t93 = sext i32 1 to i64
  %t94 = add i64 %t93, %t91
  %t95 = sub i64 %t94, 1  ; low + total_len - 1
  %t96 = icmp ne i64 %t91, 0
  %t98 = sext i32 2147483647 to i64
  %t99 = icmp sgt i64 %t95, %t98
  %t100 = and i1 %t99, %t96  ; upper-bound check (non-null result)
  br i1 %t100, label %L48, label %L49, !prof !0
L48:
  br label %L50
L50:
  %t101 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t101)  ; catenation result upper bound exceeds index subtype
  unreachable
L49:
  %a.block.bytes = add i64 %t91, 8  ; bounds and elements together
  %a.bounds.103 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.104 = getelementptr i8, ptr %a.bounds.103, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.104, ptr %a.data, i64 %t63, i1 false)
  %t105 = getelementptr i8, ptr %a.data.104, i64 %t63
  call void @llvm.memcpy.p0.p0.i64(ptr %t105, ptr %a.data.33, i64 %t69, i1 false)
  %t106 = add i64 %t63, %t69  ; past operand 2
  %t107 = getelementptr i8, ptr %a.data.104, i64 %t106
  call void @llvm.memcpy.p0.p0.i64(ptr %t107, ptr %a.data.42, i64 %t76, i1 false)
  %t108 = add i64 %t106, %t76  ; past operand 3
  %t109 = getelementptr i8, ptr %a.data.104, i64 %t108
  call void @llvm.memcpy.p0.p0.i64(ptr %t109, ptr %a.data.51, i64 %t83, i1 false)
  %t110 = add i64 %t108, %t83  ; past operand 4
  %t111 = getelementptr i8, ptr %a.data.104, i64 %t110
  call void @llvm.memcpy.p0.p0.i64(ptr %t111, ptr %a.data.57, i64 %t90, i1 false)
  %t112 = trunc i64 %t95 to i32
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  store i32 1, ptr %a1.first.addr.113
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  store i32 %t112, ptr %a1.last.addr.114
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %a.data.104, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr %a.bounds.103, 1
  %a.bounds.117 = extractvalue {ptr, ptr} %fat.116, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t124 = icmp sle i32 %a1.first.119, %a1.last.121
  %t125 = icmp slt i32 %a1.first.119, 1
  %t126 = icmp sgt i32 %a1.first.119, 2147483647
  %t127 = or i1 %t125, %t126  ; low bound outside index subtype
  %t128 = icmp slt i32 %a1.last.121, 1
  %t129 = icmp sgt i32 %a1.last.121, 2147483647
  %t130 = or i1 %t128, %t129  ; high bound outside index subtype
  %t131 = or i1 %t127, %t130
  %t132 = and i1 %t124, %t131  ; non-null dim bound outside index subtype
  br i1 %t132, label %L51, label %L52, !prof !0
L51:
  br label %L50  ; array bound outside target index subtype
L52:
  br label %L53
L53:
  br label %L41
L47:
  ; apply Fields (type conversion)
  ; apply Clean (function)
  %t134 = load {ptr, ptr}, ptr %name_s12149
  %t135 = call {ptr, ptr} @sparrow__logs__clean_s2511072277({ptr, ptr} %t134)
  %t137 = load i8, ptr %kind_s12150
  ; apply Clean (function)
  %t138 = load {ptr, ptr}, ptr %value_s12151
  %t139 = call {ptr, ptr} @sparrow__logs__clean_s2511072277({ptr, ptr} %t138)
  store i8 1, ptr %t140
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr @.bnd4, 1
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.142, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %a.data.148 = extractvalue {ptr, ptr} %fat.142, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %a.data.154 = extractvalue {ptr, ptr} %t135, 0
  store i8 2, ptr %t155
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd5, 1
  %a.bounds.158 = extractvalue {ptr, ptr} %fat.157, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %a.data.163 = extractvalue {ptr, ptr} %fat.157, 0
  store i8 %t137, ptr %t164
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr @.bnd6, 1
  %a.bounds.167 = extractvalue {ptr, ptr} %fat.166, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %a.data.172 = extractvalue {ptr, ptr} %fat.166, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %a.data.178 = extractvalue {ptr, ptr} %t139, 0
  %t179 = sext i32 %a1.first.145 to i64
  %t180 = sext i32 %a1.last.147 to i64
  %t181 = sub i64 %t180, %t179
  %t182 = add i64 %t181, 1
  %t183 = icmp sgt i64 %t179, %t180
  %t184 = select i1 %t183, i64 0, i64 %t182
  %t185 = sext i32 %a1.first.151 to i64
  %t186 = sext i32 %a1.last.153 to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = add i64 %t184, %t190
  %t192 = sext i32 %a1.first.160 to i64
  %t193 = sext i32 %a1.last.162 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = add i64 %t191, %t197
  %t199 = sext i32 %a1.first.169 to i64
  %t200 = sext i32 %a1.last.171 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = add i64 %t198, %t204
  %t206 = sext i32 %a1.first.175 to i64
  %t207 = sext i32 %a1.last.177 to i64
  %t208 = sub i64 %t207, %t206
  %t209 = add i64 %t208, 1
  %t210 = icmp sgt i64 %t206, %t207
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t212 = add i64 %t205, %t211
  %t214 = sext i32 1 to i64
  %t215 = add i64 %t214, %t212
  %t216 = sub i64 %t215, 1  ; low + total_len - 1
  %t217 = icmp ne i64 %t212, 0
  %t219 = sext i32 2147483647 to i64
  %t220 = icmp sgt i64 %t216, %t219
  %t221 = and i1 %t220, %t217  ; upper-bound check (non-null result)
  br i1 %t221, label %L54, label %L55, !prof !0
L54:
  br label %L50  ; catenation result upper bound exceeds index subtype
L55:
  %a.block.bytes.222 = add i64 %t212, 8  ; bounds and elements together
  %a.bounds.223 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.222)
  %a.data.224 = getelementptr i8, ptr %a.bounds.223, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.224, ptr %a.data.148, i64 %t184, i1 false)
  %t225 = getelementptr i8, ptr %a.data.224, i64 %t184
  call void @llvm.memcpy.p0.p0.i64(ptr %t225, ptr %a.data.154, i64 %t190, i1 false)
  %t226 = add i64 %t184, %t190  ; past operand 2
  %t227 = getelementptr i8, ptr %a.data.224, i64 %t226
  call void @llvm.memcpy.p0.p0.i64(ptr %t227, ptr %a.data.163, i64 %t197, i1 false)
  %t228 = add i64 %t226, %t197  ; past operand 3
  %t229 = getelementptr i8, ptr %a.data.224, i64 %t228
  call void @llvm.memcpy.p0.p0.i64(ptr %t229, ptr %a.data.172, i64 %t204, i1 false)
  %t230 = add i64 %t228, %t204  ; past operand 4
  %t231 = getelementptr i8, ptr %a.data.224, i64 %t230
  call void @llvm.memcpy.p0.p0.i64(ptr %t231, ptr %a.data.178, i64 %t211, i1 false)
  %t232 = trunc i64 %t216 to i32
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  store i32 1, ptr %a1.first.addr.233
  %a1.last.addr.234 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  store i32 %t232, ptr %a1.last.addr.234
  %fat.data.235 = insertvalue {ptr, ptr} undef, ptr %a.data.224, 0
  %fat.236 = insertvalue {ptr, ptr} %fat.data.235, ptr %a.bounds.223, 1
  %a.bounds.237 = extractvalue {ptr, ptr} %fat.236, 1
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.239 = load i32, ptr %a1.first.addr.238
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.241 = load i32, ptr %a1.last.addr.240
  %t244 = icmp sle i32 %a1.first.239, %a1.last.241
  %t245 = icmp slt i32 %a1.first.239, 1
  %t246 = icmp sgt i32 %a1.first.239, 2147483647
  %t247 = or i1 %t245, %t246  ; low bound outside index subtype
  %t248 = icmp slt i32 %a1.last.241, 1
  %t249 = icmp sgt i32 %a1.last.241, 2147483647
  %t250 = or i1 %t248, %t249  ; high bound outside index subtype
  %t251 = or i1 %t247, %t250
  %t252 = and i1 %t244, %t251  ; non-null dim bound outside index subtype
  br i1 %t252, label %L56, label %L57, !prof !0
L56:
  br label %L50  ; array bound outside target index subtype
L57:
  br label %L58
L58:
  br label %L41
L41:
  %t253 = phi {ptr, ptr} [ %fat.116, %L53 ], [ %fat.236, %L58 ]
  %a.data.254 = extractvalue {ptr, ptr} %t253, 0
  %a.bounds.255 = extractvalue {ptr, ptr} %t253, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %t260 = sext i32 %a1.first.257 to i64
  %t261 = sext i32 %a1.last.259 to i64
  %t262 = sub i64 %t261, %t260
  %t263 = add i64 %t262, 1
  %t264 = icmp sgt i64 %t260, %t261
  %t265 = select i1 %t264, i64 0, i64 %t263
  %t266 = mul i64 %t265, 1
  %a.block.bytes.267 = add i64 %t266, 8  ; bounds and elements together
  %a.bounds.268 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.267)
  %a.data.269 = getelementptr i8, ptr %a.bounds.268, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.268, ptr %a.bounds.255, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.269, ptr %a.data.254, i64 %t266, i1 false)
  %fat.data.270 = insertvalue {ptr, ptr} undef, ptr %a.data.269, 0
  %fat.271 = insertvalue {ptr, ptr} %fat.data.270, ptr %a.bounds.268, 1
  ret {ptr, ptr} %fat.271
}


; ============================================================
; FUNCTION Field
  ; [sparrow-logs.adb:35:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12152 = alloca {ptr, ptr}
  %value_s12153 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %name_s12152
  store {ptr, ptr} %p1, ptr %value_s12153
  ; [sparrow-logs.adb:35:68]
  ; RETURN from Field
  ; apply Make (function)
  %t5 = load {ptr, ptr}, ptr %name_s12152
  %t6 = add i8 0, 115
  %t9 = zext i8 %t6 to i32
  %t10 = icmp sge i32 %t9, 0
  %t11 = icmp sle i32 %t9, 255
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L62, label %L61, !prof !1
L61:
  br label %L63
L63:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L62:
  %t14 = load {ptr, ptr}, ptr %value_s12153
  %t15 = call {ptr, ptr} @sparrow__logs__make_s4114847253({ptr, ptr} %t5, i8 %t6, {ptr, ptr} %t14)
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = mul i64 %t27, 1
  %a.block.bytes = add i64 %t28, 8  ; bounds and elements together
  %a.bounds.30 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.31 = getelementptr i8, ptr %a.bounds.30, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.30, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.31, ptr %a.data, i64 %t28, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.30, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Field
  ; [sparrow-logs.adb:37:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %p0, i64 %p1) inlinehint {
entry:
  %name_s12154 = alloca {ptr, ptr}
  %value_s12155 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L65, label %L64, !prof !1  ; stack extent probe
L64:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L65
L65:
  store {ptr, ptr} %p0, ptr %name_s12154
  store i64 %p1, ptr %value_s12155
  ; [sparrow-logs.adb:38:12]
  ; RETURN from Field
  ; apply Make (function)
  %t5 = load {ptr, ptr}, ptr %name_s12154
  %t6 = add i8 0, 110
  %t9 = zext i8 %t6 to i32
  %t10 = icmp sge i32 %t9, 0
  %t11 = icmp sle i32 %t9, 255
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L67, label %L66, !prof !1
L66:
  br label %L68
L68:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L67:
  ; apply Decimal_Image (function)
  %t14 = load i64, ptr %value_s12155
  %t15 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t14)
  %t16 = call {ptr, ptr} @sparrow__logs__make_s4114847253({ptr, ptr} %t5, i8 %t6, {ptr, ptr} %t15)
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 1
  %a.block.bytes = add i64 %t29, 8  ; bounds and elements together
  %a.bounds.31 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.32 = getelementptr i8, ptr %a.bounds.31, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.31, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.32, ptr %a.data, i64 %t29, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.31, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Field
  ; [sparrow-logs.adb:40:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__field_s3738088511({ptr, ptr} %p0, i8 %p1) inlinehint {
entry:
  %name_s12156 = alloca {ptr, ptr}
  %value_s12157 = alloca i8
  store {ptr, ptr} %p0, ptr %name_s12156
  store i8 %p1, ptr %value_s12157
  ; [sparrow-logs.adb:41:12]
  ; RETURN from Field
  ; apply Make (function)
  %t5 = load {ptr, ptr}, ptr %name_s12156
  %t6 = add i8 0, 98
  %t9 = zext i8 %t6 to i32
  %t10 = icmp sge i32 %t9, 0
  %t11 = icmp sle i32 %t9, 255
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L72, label %L71, !prof !1
L71:
  br label %L73
L73:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L72:
  ; [sparrow-logs.adb:41:25]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t14 = load i8, ptr %value_s12157, !range !7
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L75, label %L76  ; IF expression condition
L75:
  %t16 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  br label %L77
L77:
  br label %L74
L76:
  %t19 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd8, 1
  br label %L78
L78:
  br label %L74
L74:
  %t22 = phi {ptr, ptr} [ %fat, %L77 ], [ %fat.21, %L78 ]
  %t23 = call {ptr, ptr} @sparrow__logs__make_s4114847253({ptr, ptr} %t5, i8 %t6, {ptr, ptr} %t22)
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %a.block.bytes = add i64 %t36, 8  ; bounds and elements together
  %a.bounds.38 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.39 = getelementptr i8, ptr %a.bounds.38, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.38, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.39, ptr %a.data, i64 %t36, i1 false)
  %fat.data.40 = insertvalue {ptr, ptr} undef, ptr %a.data.39, 0
  %fat.41 = insertvalue {ptr, ptr} %fat.data.40, ptr %a.bounds.38, 1
  ret {ptr, ptr} %fat.41
}


; ============================================================
; FUNCTION Field
  ; [sparrow-logs.adb:45:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__field_s4142691905({ptr, ptr} %p0, i64 %p1) inlinehint {
entry:
  %name_s12159 = alloca {ptr, ptr}
  %value_s12160 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L80, label %L79, !prof !1  ; stack extent probe
L79:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L80
L80:
  store {ptr, ptr} %p0, ptr %name_s12159
  store i64 %p1, ptr %value_s12160
  ; [sparrow-logs.adb:45:73]
  ; RETURN from Field
  ; apply Make (function)
  %t5 = load {ptr, ptr}, ptr %name_s12159
  %t6 = add i8 0, 110
  %t9 = zext i8 %t6 to i32
  %t10 = icmp sge i32 %t9, 0
  %t11 = icmp sle i32 %t9, 255
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L82, label %L81, !prof !1
L81:
  br label %L83
L83:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L82:
  ; apply Milliseconds_Image (function)
  %t14 = load i64, ptr %value_s12160
  %t15 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t16 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t17 = icmp sge i64 %t14, %t15
  %t18 = icmp sle i64 %t14, %t16
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L85, label %L84, !prof !1
L84:
  br label %L83  ; bound check
L85:
  %t20 = call {ptr, ptr} @sparrow__logs__milliseconds_image_s3417966994(i64 %t14)
  %t21 = call {ptr, ptr} @sparrow__logs__make_s4114847253({ptr, ptr} %t5, i8 %t6, {ptr, ptr} %t20)
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = mul i64 %t33, 1
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %a.bounds.36 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.37 = getelementptr i8, ptr %a.bounds.36, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.36, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.37, ptr %a.data, i64 %t34, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.36, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Enabled
  ; [sparrow-logs.adb:47:4]
; ============================================================
define i8 @sparrow__logs__enabled_s2965963150(i8 %p0) inlinehint nounwind uwtable {
entry:
  %at_level_s12161 = alloca i8
  store i8 %p0, ptr %at_level_s12161
  ; [sparrow-logs.adb:47:68]
  ; RETURN from Enabled
  %t5 = load i8, ptr %at_level_s12161, !range !8
  %t6 = load atomic volatile i8, ptr @sparrow__logs__threshold_now seq_cst, align 1
  %t7 = icmp sge i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t8
}


; ============================================================
; PROCEDURE Configure
  ; [sparrow-logs.adb:49:4]
; ============================================================
define void @sparrow__logs__configure_s2561426150(i8 %p0, i8 %p1) nounwind uwtable {
entry:
  %threshold_s12162 = alloca i8
  %style_s12163 = alloca i8
  store i8 %p0, ptr %threshold_s12162
  store i8 %p1, ptr %style_s12163
  ; [sparrow-logs.adb:50:7]
  ; ASSIGN Threshold_Now :=
  %t5 = load i8, ptr %threshold_s12162, !range !8
  ; bound check omitted: the operands confine the value to Level
  store atomic volatile i8 %t5, ptr @sparrow__logs__threshold_now seq_cst, align 1  ; assignment
  ; [sparrow-logs.adb:51:7]
  ; ASSIGN Style_Now :=
  %t7 = load i8, ptr %style_s12163, !range !7
  ; bound check omitted: the operands confine the value to Format
  store atomic volatile i8 %t7, ptr @sparrow__logs__style_now seq_cst, align 1  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Set_Sink
  ; [sparrow-logs.adb:54:4]
; ============================================================
define void @sparrow__logs__set_sink_s3361721162({ptr, ptr} %p0) nounwind uwtable {
entry:
  %to_s12164 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %to_s12164
  ; [sparrow-logs.adb:55:7]
  ; ASSIGN Sink_Now :=
  %t5 = load {ptr, ptr}, ptr %to_s12164
  store {ptr, ptr} %t5, ptr @sparrow__logs__sink_now  ; assignment
  ret void
}

  ; [sparrow-logs.adb:61:4]
  ; CONST Hex : {ptr, ptr}
@sparrow__logs__hex.data = linkonce_odr constant [16 x i8] c"0123456789abcdef"
@sparrow__logs__hex.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 16 }
@sparrow__logs__hex = linkonce_odr constant {ptr, ptr} { ptr @sparrow__logs__hex.data, ptr @sparrow__logs__hex.bounds }

; ============================================================
; PROCEDURE Put
  ; [sparrow-logs.adb:63:4]
; ============================================================
define void @sparrow__logs__put_s4114229120(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, {ptr, ptr} %p2) {
entry:
  %part_s12169 = alloca {ptr, ptr}
  %into_s12167 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %last_s12168 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %part_s12169
  ; [sparrow-logs.adb:64:7]
  ; ASSIGN indexed/slice :=
  %t5 = load {ptr, ptr}, ptr %into_s12167
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = load i32, ptr %last_s12168, !range !9
  %t13 = add i32 0, 1
  %t15 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t12, i32 %t13)
  %t16 = extractvalue {i32, i1} %t15, 0
  %t17 = extractvalue {i32, i1} %t15, 1
  br i1 %t17, label %L94, label %L95, !prof !0
L94:
  br label %L96
L96:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; arithmetic overflow
  unreachable
L95:
  %t19 = load i32, ptr %last_s12168, !range !9
  %t21 = load {ptr, ptr}, ptr %part_s12169
  %a.bounds.22 = extractvalue {ptr, ptr} %t21, 1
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
  %t34 = sext i32 %t19 to i64
  %t35 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t34, i64 %t32)
  %t36 = extractvalue {i64, i1} %t35, 0
  %t37 = extractvalue {i64, i1} %t35, 1
  br i1 %t37, label %L97, label %L98, !prof !0
L97:
  br label %L96  ; arithmetic overflow
L98:
  %t38 = sext i32 %t16 to i64
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last to i64
  %t41 = icmp slt i64 %t38, %t39
  %t42 = icmp sgt i64 %t38, %t40
  %t43 = or i1 %t41, %t42
  %t44 = icmp slt i64 %t36, %t39
  %t45 = or i1 %t43, %t44
  %t46 = icmp sgt i64 %t36, %t40
  %t47 = or i1 %t45, %t46
  %t48 = icmp sle i64 %t38, %t36
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L99, label %L100, !prof !0
L99:
  br label %L96  ; slice bound outside array
L100:
  %t50 = sub i64 %t38, %t39  ; slice start - array low
  %t51 = sext i64 %t38 to i128
  %t52 = sext i64 %t36 to i128
  %t53 = sub i128 %t52, %t51
  %t54 = add i128 %t53, 1
  %t55 = icmp sgt i128 %t51, %t52
  %t56 = select i1 %t55, i128 0, i128 %t54
  %t57 = trunc i128 %t56 to i64
  %t58 = load {ptr, ptr}, ptr %part_s12169
  %a.data.60 = extractvalue {ptr, ptr} %t58, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t58, 1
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
  %t73 = icmp ne i64 %t72, %t57
  br i1 %t73, label %L101, label %L102, !prof !0
L101:
  br label %L96  ; length check failed
L102:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t50  ; &A (component)
  %a.elt.addr.75 = getelementptr inbounds [1 x i8], ptr %a.data.60, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.75, i64 %t57, i1 false)
  ; [sparrow-logs.adb:65:7]
  ; ASSIGN Last :=
  %t76 = load i32, ptr %last_s12168, !range !9
  %t78 = load {ptr, ptr}, ptr %part_s12169
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %t84 = sext i32 %a1.first.81 to i64
  %t85 = sext i32 %a1.last.83 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t91 = sext i32 %t76 to i64
  %t92 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t91, i64 %t89)
  %t93 = extractvalue {i64, i1} %t92, 0
  %t94 = extractvalue {i64, i1} %t92, 1
  br i1 %t94, label %L103, label %L104, !prof !0
L103:
  br label %L96  ; arithmetic overflow
L104:
  %t98 = sext i32 0 to i64
  %t99 = sext i32 2147483647 to i64
  %t100 = icmp sge i64 %t93, %t98
  %t101 = icmp sle i64 %t93, %t99
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L106, label %L105, !prof !1
L105:
  br label %L96  ; bound check
L106:
  %t103 = trunc i64 %t93 to i32
  store i32 %t103, ptr %last_s12168  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put
  ; [sparrow-logs.adb:68:4]
; ============================================================
define void @sparrow__logs__put_s2933835437(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, i8 %p2) {
entry:
  %symbol_s12173 = alloca i8
  %into_s12171 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %last_s12172 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %symbol_s12173
  ; [sparrow-logs.adb:69:7]
  ; ASSIGN Last :=
  %t5 = load i32, ptr %last_s12172, !range !9
  %t6 = add i32 0, 1
  %t8 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t5, i32 %t6)
  %t9 = extractvalue {i32, i1} %t8, 0
  %t10 = extractvalue {i32, i1} %t8, 1
  br i1 %t10, label %L109, label %L110, !prof !0
L109:
  br label %L111
L111:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; arithmetic overflow
  unreachable
L110:
  %t15 = icmp sge i32 %t9, 0
  %t16 = icmp sle i32 %t9, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L113, label %L112, !prof !1
L112:
  br label %L111  ; bound check
L113:
  store i32 %t9, ptr %last_s12172  ; assignment
  ; [sparrow-logs.adb:70:7]
  ; ASSIGN indexed/slice :=
  %t18 = load {ptr, ptr}, ptr %into_s12171
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = load i32, ptr %last_s12172, !range !9
  %a.last = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t27  ; index - first
  %t30 = sub i64 %t28, %t27
  %t31 = add i64 %t30, 1
  %t32 = icmp slt i64 %t31, 1
  %index.room = select i1 %t32, i64 0, i64 %t31  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L114, label %L115, !prof !0
L114:
  br label %L111  ; index check failed
L115:
  %t35 = sext i32 %t25 to i64
  %t36 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t35, %t36  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t39 = load i8, ptr %symbol_s12173
  ; bound check omitted: the operands confine the value to Char
  store i8 %t39, ptr %a.elt.addr  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Put_Json
  ; [sparrow-logs.adb:75:4]
; ============================================================
define void @sparrow__logs__put_json_s4114229120(ptr nonnull %p0, ptr nonnull dereferenceable(4) %p1, {ptr, ptr} %p2) {
entry:
  %__frame_base = alloca i8, i64 32, align 16
  %text_s12177 = alloca {ptr, ptr}
  %valid_s12180 = alloca i8, align 4
  %t8 = alloca i8
  %symbol__component_s12376 = alloca ptr  ; the component this iteration names
  %t9 = alloca i64  ; which component the iteration is at
  %symbol__component_s12183 = alloca ptr  ; the component this iteration names
  %t49 = alloca i64  ; which component the iteration is at
  %t73 = alloca i32  ; copy-in/copy-out temp
  %t86 = alloca i32  ; copy-in/copy-out temp
  %t99 = alloca i32  ; copy-in/copy-out temp
  %t112 = alloca i32  ; copy-in/copy-out temp
  %t125 = alloca i32  ; copy-in/copy-out temp
  %t148 = alloca i32  ; copy-in/copy-out temp
  %t174 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L117, label %L116, !prof !1  ; stack extent probe
L116:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L117
L117:
  ; Frame for nested function access
  %into_s12175 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %last_s12176 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 16
  store ptr %p1, ptr %t6
  store {ptr, ptr} %p2, ptr %text_s12177
  ; [sparrow-logs.adb:76:7]
  ; CONST Valid : i8
  ; [sparrow-logs.adb:76:36]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t8
  ; [sparrow-logs.adb:76:36]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t10 = load {ptr, ptr}, ptr %text_s12177
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %Symbol.last = sub i64 %t22, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t22, 0
  br i1 %Symbol.none, label %L123, label %L120, !prof !5  ; -> loop.exit / loop.init
L120:
  store i64 0, ptr %t9
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L121
L121:
  %t27 = load i64, ptr %t9
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t27  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12376  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t30 = load ptr, ptr %symbol__component_s12376  ; renamed address
  %t29 = load i8, ptr %t30
  %t32 = add i32 0, 128
  %t33 = icmp slt i32 %t32, 0
  br i1 %t33, label %L126, label %L124, !prof !0
L124:
  %t34 = icmp sgt i32 %t32, 255
  br i1 %t34, label %L126, label %L125, !prof !0
L126:
  br label %L127
L127:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; 'VAL
  unreachable
L125:
  %t36 = trunc i32 %t32 to i8
  %t37 = icmp ult i8 %t29, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L128, label %L129  ; the predicate decides / the domain goes on
L129:
  br label %L119
L128:
  br label %L122
L122:
  %t40 = icmp eq i64 %t27, %Symbol.last
  br i1 %t40, label %L123, label %L130  ; -> loop.exit / loop.inc
L130:
  %t41 = add nsw i64 %t27, 1
  store i64 %t41, ptr %t9
  br label %L121
L123:
  br label %L118
  ; -- the predicate decided the value before the domain ran out
L119:
  store i8 0, ptr %t8
  br label %L118
L118:
  %t42 = load i8, ptr %t8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check133
Lorelse_check133:
  br i1 %t43, label %Lorelse_done132, label %Lorelse_right131
Lorelse_right131:
  ; apply Valid_Utf8 (function)
  %t44 = load {ptr, ptr}, ptr %text_s12177
  %t45 = call i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %t44)
  %t46 = icmp ne i8 %t45, 0
  br label %Lorelse_merge134
Lorelse_merge134:
  br label %Lorelse_done132
Lorelse_done132:
  %t47 = phi i1 [ true, %Lorelse_check133 ], [ %t46, %Lorelse_merge134 ]
  %t48 = zext i1 %t47 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t48, ptr %valid_s12180
  store i1 true, ptr @put_code_s12181.elab  ; Put_Code body elaborated
  ; [sparrow-logs.adb:85:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t50 = load {ptr, ptr}, ptr %text_s12177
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
  %Symbol.last.63 = sub i64 %t62, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none.65 = icmp sle i64 %t62, 0
  br i1 %Symbol.none.65, label %L138, label %L135, !prof !5  ; -> loop.exit / loop.init
L135:
  store i64 0, ptr %t49
  %iteration.mark.66 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L136
L136:
  %t67 = load i64, ptr %t49
  %a.elt.addr.68 = getelementptr inbounds i8, ptr %a.data.51, i64 %t67  ; &A (I)
  store ptr %a.elt.addr.68, ptr %symbol__component_s12183  ; the component this iteration names
  ; [sparrow-logs.adb:86:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t70 = load ptr, ptr %symbol__component_s12183  ; renamed address
  %t69 = load i8, ptr %t70
  ; -- dispatch 8 alternative(s): 163 switch entry(s), 0 range compare(s)
  switch i8 %t69, label %L147 [ i8 34, label %L140 i8 92, label %L141 i8 10, label %L142 i8 13, label %L143 i8 9, label %L144 i8 0, label %L145 i8 1, label %L145 i8 2, label %L145 i8 3, label %L145 i8 4, label %L145 i8 5, label %L145 i8 6, label %L145 i8 7, label %L145 i8 8, label %L145 i8 11, label %L145 i8 12, label %L145 i8 14, label %L145 i8 15, label %L145 i8 16, label %L145 i8 17, label %L145 i8 18, label %L145 i8 19, label %L145 i8 20, label %L145 i8 21, label %L145 i8 22, label %L145 i8 23, label %L145 i8 24, label %L145 i8 25, label %L145 i8 26, label %L145 i8 27, label %L145 i8 28, label %L145 i8 29, label %L145 i8 30, label %L145 i8 31, label %L145 i8 127, label %L145 i8 128, label %L146 i8 129, label %L146 i8 130, label %L146 i8 131, label %L146 i8 132, label %L146 i8 133, label %L146 i8 134, label %L146 i8 135, label %L146 i8 136, label %L146 i8 137, label %L146 i8 138, label %L146 i8 139, label %L146 i8 140, label %L146 i8 141, label %L146 i8 142, label %L146 i8 143, label %L146 i8 144, label %L146 i8 145, label %L146 i8 146, label %L146 i8 147, label %L146 i8 148, label %L146 i8 149, label %L146 i8 150, label %L146 i8 151, label %L146 i8 152, label %L146 i8 153, label %L146 i8 154, label %L146 i8 155, label %L146 i8 156, label %L146 i8 157, label %L146 i8 158, label %L146 i8 159, label %L146 i8 160, label %L146 i8 161, label %L146 i8 162, label %L146 i8 163, label %L146 i8 164, label %L146 i8 165, label %L146 i8 166, label %L146 i8 167, label %L146 i8 168, label %L146 i8 169, label %L146 i8 170, label %L146 i8 171, label %L146 i8 172, label %L146 i8 173, label %L146 i8 174, label %L146 i8 175, label %L146 i8 176, label %L146 i8 177, label %L146 i8 178, label %L146 i8 179, label %L146 i8 180, label %L146 i8 181, label %L146 i8 182, label %L146 i8 183, label %L146 i8 184, label %L146 i8 185, label %L146 i8 186, label %L146 i8 187, label %L146 i8 188, label %L146 i8 189, label %L146 i8 190, label %L146 i8 191, label %L146 i8 192, label %L146 i8 193, label %L146 i8 194, label %L146 i8 195, label %L146 i8 196, label %L146 i8 197, label %L146 i8 198, label %L146 i8 199, label %L146 i8 200, label %L146 i8 201, label %L146 i8 202, label %L146 i8 203, label %L146 i8 204, label %L146 i8 205, label %L146 i8 206, label %L146 i8 207, label %L146 i8 208, label %L146 i8 209, label %L146 i8 210, label %L146 i8 211, label %L146 i8 212, label %L146 i8 213, label %L146 i8 214, label %L146 i8 215, label %L146 i8 216, label %L146 i8 217, label %L146 i8 218, label %L146 i8 219, label %L146 i8 220, label %L146 i8 221, label %L146 i8 222, label %L146 i8 223, label %L146 i8 224, label %L146 i8 225, label %L146 i8 226, label %L146 i8 227, label %L146 i8 228, label %L146 i8 229, label %L146 i8 230, label %L146 i8 231, label %L146 i8 232, label %L146 i8 233, label %L146 i8 234, label %L146 i8 235, label %L146 i8 236, label %L146 i8 237, label %L146 i8 238, label %L146 i8 239, label %L146 i8 240, label %L146 i8 241, label %L146 i8 242, label %L146 i8 243, label %L146 i8 244, label %L146 i8 245, label %L146 i8 246, label %L146 i8 247, label %L146 i8 248, label %L146 i8 249, label %L146 i8 250, label %L146 i8 251, label %L146 i8 252, label %L146 i8 253, label %L146 i8 254, label %L146 i8 255, label %L146 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L140)
L140:
  ; [sparrow-logs.adb:87:30]
  ; CALL Put
  ; apply Put (procedure)
  %t74 = load i32, ptr %last_s12176
  store i32 %t74, ptr %t73  ; copy-in
  %t75 = getelementptr [2 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd9, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12175, ptr %t73, {ptr, ptr} %fat)
  %t78 = load i32, ptr %t73  ; copy-out
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L149, label %L148, !prof !1
L148:
  br label %L127  ; bound check
L149:
  store i32 %t78, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- alternative #2 body (L141)
L141:
  ; [sparrow-logs.adb:88:30]
  ; CALL Put
  ; apply Put (procedure)
  %t87 = load i32, ptr %last_s12176
  store i32 %t87, ptr %t86  ; copy-in
  %t88 = getelementptr [2 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr @.bnd10, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12175, ptr %t86, {ptr, ptr} %fat.90)
  %t91 = load i32, ptr %t86  ; copy-out
  %t94 = icmp sge i32 %t91, 0
  %t95 = icmp sle i32 %t91, 2147483647
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L151, label %L150, !prof !1
L150:
  br label %L127  ; bound check
L151:
  store i32 %t91, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- alternative #3 body (L142)
L142:
  ; [sparrow-logs.adb:89:24]
  ; CALL Put
  ; apply Put (procedure)
  %t100 = load i32, ptr %last_s12176
  store i32 %t100, ptr %t99  ; copy-in
  %t101 = getelementptr [2 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd11, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12175, ptr %t99, {ptr, ptr} %fat.103)
  %t104 = load i32, ptr %t99  ; copy-out
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L153, label %L152, !prof !1
L152:
  br label %L127  ; bound check
L153:
  store i32 %t104, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- alternative #4 body (L143)
L143:
  ; [sparrow-logs.adb:90:24]
  ; CALL Put
  ; apply Put (procedure)
  %t113 = load i32, ptr %last_s12176
  store i32 %t113, ptr %t112  ; copy-in
  %t114 = getelementptr [2 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd12, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12175, ptr %t112, {ptr, ptr} %fat.116)
  %t117 = load i32, ptr %t112  ; copy-out
  %t120 = icmp sge i32 %t117, 0
  %t121 = icmp sle i32 %t117, 2147483647
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L155, label %L154, !prof !1
L154:
  br label %L127  ; bound check
L155:
  store i32 %t117, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- alternative #5 body (L144)
L144:
  ; [sparrow-logs.adb:91:24]
  ; CALL Put
  ; apply Put (procedure)
  %t126 = load i32, ptr %last_s12176
  store i32 %t126, ptr %t125  ; copy-in
  %t127 = getelementptr [2 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.128 = insertvalue {ptr, ptr} undef, ptr %t127, 0
  %fat.129 = insertvalue {ptr, ptr} %fat.data.128, ptr @.bnd13, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12175, ptr %t125, {ptr, ptr} %fat.129)
  %t130 = load i32, ptr %t125  ; copy-out
  %t133 = icmp sge i32 %t130, 0
  %t134 = icmp sle i32 %t130, 2147483647
  %t135 = and i1 %t133, %t134
  br i1 %t135, label %L157, label %L156, !prof !1
L156:
  br label %L127  ; bound check
L157:
  store i32 %t130, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- alternative #6 body (L145)
L145:
  ; [sparrow-logs.adb:94:16]
  ; CALL Put_Code
  ; apply Put_Code (procedure)
  %t137 = load ptr, ptr %symbol__component_s12183  ; renamed address
  %t136 = load i8, ptr %t137
  %t140 = zext i8 %t136 to i32
  %t141 = icmp sge i32 %t140, 0
  %t142 = icmp sle i32 %t140, 255
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L159, label %L158, !prof !1
L158:
  br label %L127  ; bound check
L159:
  call void @put_code_s12181(ptr %__frame_base, i8 %t136)
  br label %L139
  ; -- alternative #7 body (L146)
L146:
  ; [sparrow-logs.adb:96:16]
  ; IF statement
  ; -- evaluate condition
  %t144 = load i8, ptr %valid_s12180, !range !7
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L161, label %L162  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L161:
  ; [sparrow-logs.adb:97:19]
  ; CALL Put
  ; apply Put (procedure)
  %t149 = load i32, ptr %last_s12176
  store i32 %t149, ptr %t148  ; copy-in
  %t151 = load ptr, ptr %symbol__component_s12183  ; renamed address
  %t150 = load i8, ptr %t151
  %t154 = zext i8 %t150 to i32
  %t155 = icmp sge i32 %t154, 0
  %t156 = icmp sle i32 %t154, 255
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L164, label %L163, !prof !1
L163:
  br label %L127  ; bound check
L164:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12175, ptr %t148, i8 %t150)
  %t158 = load i32, ptr %t148  ; copy-out
  %t161 = icmp sge i32 %t158, 0
  %t162 = icmp sle i32 %t158, 2147483647
  %t163 = and i1 %t161, %t162
  br i1 %t163, label %L166, label %L165, !prof !1
L165:
  br label %L127  ; bound check
L166:
  store i32 %t158, ptr %last_s12176  ; OUT param copy-back
  br label %L160
L162:
  ; -- ELSE branch
  ; [sparrow-logs.adb:99:19]
  ; CALL Put_Code
  ; apply Put_Code (procedure)
  %t165 = load ptr, ptr %symbol__component_s12183  ; renamed address
  %t164 = load i8, ptr %t165
  %t168 = zext i8 %t164 to i32
  %t169 = icmp sge i32 %t168, 0
  %t170 = icmp sle i32 %t168, 255
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L168, label %L167, !prof !1
L167:
  br label %L127  ; bound check
L168:
  call void @put_code_s12181(ptr %__frame_base, i8 %t164)
  br label %L160
  ; -- END IF
L160:
  br label %L139
  ; -- alternative #8 body (L147)
L147:
  ; [sparrow-logs.adb:101:28]
  ; CALL Put
  ; apply Put (procedure)
  %t175 = load i32, ptr %last_s12176
  store i32 %t175, ptr %t174  ; copy-in
  %t177 = load ptr, ptr %symbol__component_s12183  ; renamed address
  %t176 = load i8, ptr %t177
  %t180 = zext i8 %t176 to i32
  %t181 = icmp sge i32 %t180, 0
  %t182 = icmp sle i32 %t180, 255
  %t183 = and i1 %t181, %t182
  br i1 %t183, label %L170, label %L169, !prof !1
L169:
  br label %L127  ; bound check
L170:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12175, ptr %t174, i8 %t176)
  %t184 = load i32, ptr %t174  ; copy-out
  %t187 = icmp sge i32 %t184, 0
  %t188 = icmp sle i32 %t184, 2147483647
  %t189 = and i1 %t187, %t188
  br i1 %t189, label %L172, label %L171, !prof !1
L171:
  br label %L127  ; bound check
L172:
  store i32 %t184, ptr %last_s12176  ; OUT param copy-back
  br label %L139
  ; -- END CASE (L139)
L139:
  br label %L137
L137:
  %t190 = icmp eq i64 %t67, %Symbol.last.63
  br i1 %t190, label %L138, label %L173  ; -> loop.exit / loop.inc
L173:
  %t191 = add nsw i64 %t67, 1
  store i64 %t191, ptr %t49
  br label %L136
L138:
  ret void
}


; ============================================================
; PROCEDURE Put_Code (nested)
  ; [sparrow-logs.adb:79:7]
; ============================================================
define internal void @put_code_s12181(ptr %__parent_frame, i8 %p0) {
entry:
  %symbol_s12182 = alloca i8
  %t9 = alloca i32  ; copy-in/copy-out temp
  %t23 = alloca i32  ; copy-in/copy-out temp
  %t70 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.into_s12175 = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.last_s12176 = load ptr, ptr %t6
  store i8 %p0, ptr %symbol_s12182
  ; [sparrow-logs.adb:80:10]
  ; CALL Put
  ; apply Put (procedure)
  %t10 = load i32, ptr %__frame.last_s12176
  store i32 %t10, ptr %t9  ; copy-in
  %t11 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd14, 1
  call void @sparrow__logs__put_s4114229120(ptr %__frame.into_s12175, ptr %t9, {ptr, ptr} %fat)
  %t14 = load i32, ptr %t9  ; copy-out
  %t17 = icmp sge i32 %t14, 0
  %t18 = icmp sle i32 %t14, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L177, label %L176, !prof !1
L176:
  br label %L178
L178:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L177:
  store i32 %t14, ptr %__frame.last_s12176  ; OUT param copy-back
  ; [sparrow-logs.adb:81:10]
  ; CALL Put
  ; apply Put (procedure)
  %t24 = load i32, ptr %__frame.last_s12176
  store i32 %t24, ptr %t23  ; copy-in
  ; apply Hex (symbol)
  %t25 = load {ptr, ptr}, ptr @sparrow__logs__hex
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t33 = load i8, ptr %symbol_s12182
  %t34 = zext i8 %t33 to i32
  %t35 = add i32 0, 16
  %t36 = sdiv i32 %t34, %t35
  %t37 = add i32 0, 1
  %t39 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t36, i32 %t37)
  %t40 = extractvalue {i32, i1} %t39, 0
  %t41 = extractvalue {i32, i1} %t39, 1
  br i1 %t41, label %L179, label %L180, !prof !0
L179:
  br label %L178  ; arithmetic overflow
L180:
  %a.last = sext i32 %t40 to i64
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t43  ; index - first
  %t46 = sub i64 %t44, %t43
  %t47 = add i64 %t46, 1
  %t48 = icmp slt i64 %t47, 1
  %index.room = select i1 %t48, i64 0, i64 %t47  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L181, label %L182, !prof !0
L181:
  br label %L178  ; index check failed
L182:
  %t51 = sext i32 %t40 to i64
  %t52 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t51, %t52  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t58 = zext i8 %a.elt to i32
  %t59 = icmp sge i32 %t58, 0
  %t60 = icmp sle i32 %t58, 255
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L184, label %L183, !prof !1
L183:
  br label %L178  ; bound check
L184:
  call void @sparrow__logs__put_s2933835437(ptr %__frame.into_s12175, ptr %t23, i8 %a.elt)
  %t62 = load i32, ptr %t23  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L186, label %L185, !prof !1
L185:
  br label %L178  ; bound check
L186:
  store i32 %t62, ptr %__frame.last_s12176  ; OUT param copy-back
  ; [sparrow-logs.adb:82:10]
  ; CALL Put
  ; apply Put (procedure)
  %t71 = load i32, ptr %__frame.last_s12176
  store i32 %t71, ptr %t70  ; copy-in
  ; apply Hex (symbol)
  %t72 = load {ptr, ptr}, ptr @sparrow__logs__hex
  %a.data.73 = extractvalue {ptr, ptr} %t72, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t80 = load i8, ptr %symbol_s12182
  %t81 = zext i8 %t80 to i32
  %t82 = add i32 0, 16
  %t83 = and i32 %t81, 15  ; mod a power of two
  %t84 = add i32 0, 1
  %t86 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t83, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L187, label %L188, !prof !0
L187:
  br label %L178  ; arithmetic overflow
L188:
  %a.last.89 = sext i32 %t87 to i64
  %t90 = sext i32 %a1.first.76 to i64
  %t91 = sext i32 %a1.last.78 to i64
  %index.offset.92 = sub i64 %a.last.89, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room.96 = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside.97 = icmp uge i64 %index.offset.92, %index.room.96
  br i1 %index.outside.97, label %L189, label %L190, !prof !0
L189:
  br label %L178  ; index check failed
L190:
  %t98 = sext i32 %t87 to i64
  %t99 = sext i32 %a1.first.76 to i64
  %elt.offset.100 = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr.101 = getelementptr inbounds i8, ptr %a.data.73, i64 %elt.offset.100  ; &A (I)
  %a.elt.102 = load i8, ptr %a.elt.addr.101  ; A (I)
  %t105 = zext i8 %a.elt.102 to i32
  %t106 = icmp sge i32 %t105, 0
  %t107 = icmp sle i32 %t105, 255
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L192, label %L191, !prof !1
L191:
  br label %L178  ; bound check
L192:
  call void @sparrow__logs__put_s2933835437(ptr %__frame.into_s12175, ptr %t70, i8 %a.elt.102)
  %t109 = load i32, ptr %t70  ; copy-out
  %t112 = icmp sge i32 %t109, 0
  %t113 = icmp sle i32 %t109, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L194, label %L193, !prof !1
L193:
  br label %L178  ; bound check
L194:
  store i32 %t109, ptr %__frame.last_s12176  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Put_Text_Value
  ; [sparrow-logs.adb:107:4]
; ============================================================
define void @sparrow__logs__put_text_value_s4114229120(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, {ptr, ptr} %p2) {
entry:
  %text_s12188 = alloca {ptr, ptr}
  %t24 = alloca i8
  %symbol__component_s12378 = alloca ptr  ; the component this iteration names
  %t25 = alloca i64  ; which component the iteration is at
  %t59 = alloca i1  ; membership choices
  %t94 = alloca i32  ; copy-in/copy-out temp
  %t106 = alloca i32  ; copy-in/copy-out temp
  %t123 = alloca i32  ; copy-in/copy-out temp
  %t134 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L196, label %L195, !prof !1  ; stack extent probe
L195:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L196
L196:
  %into_s12186 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %last_s12187 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %text_s12188
  ; [sparrow-logs.adb:108:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %text_s12188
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check200
Landthen_check200:
  br i1 %t22, label %Landthen_right198, label %Landthen_done199
Landthen_right198:
  ; [sparrow-logs.adb:109:19]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t24
  ; [sparrow-logs.adb:109:19]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t26 = load {ptr, ptr}, ptr %text_s12188
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = sext i32 %a1.first.30 to i64
  %t34 = sext i32 %a1.last.32 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %Symbol.last = sub i64 %t38, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t38, 0
  br i1 %Symbol.none, label %L206, label %L203, !prof !5  ; -> loop.exit / loop.init
L203:
  store i64 0, ptr %t25
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L204
L204:
  %t43 = load i64, ptr %t25
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t43  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12378  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t46 = load ptr, ptr %symbol__component_s12378  ; renamed address
  %t45 = load i8, ptr %t46
  %t47 = add i8 0, 33
  %t48 = add i8 0, 126
  %t49 = zext i8 %t45 to i32
  %t50 = zext i8 %t47 to i32
  %t51 = zext i8 %t48 to i32
  %t52 = icmp sge i32 %t49, %t50
  %t53 = icmp sle i32 %t49, %t51
  %t54 = and i1 %t52, %t53
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_check209
Landthen_check209:
  br i1 %t56, label %Landthen_right207, label %Landthen_done208
Landthen_right207:
  %t58 = load ptr, ptr %symbol__component_s12378  ; renamed address
  %t57 = load i8, ptr %t58
  store i1 true, ptr %t59
  %t60 = add i8 0, 34
  %t61 = icmp eq i8 %t57, %t60
  %t62 = xor i1 %t61, 1
  %t63 = load i1, ptr %t59
  %t64 = and i1 %t63, %t62
  store i1 %t64, ptr %t59
  %t65 = load i1, ptr %t59
  br i1 %t65, label %L211, label %L210  ; try the next choice while none has matched
L211:
  %t66 = add i8 0, 61
  %t67 = icmp eq i8 %t57, %t66
  %t68 = xor i1 %t67, 1
  %t69 = load i1, ptr %t59
  %t70 = and i1 %t69, %t68
  store i1 %t70, ptr %t59
  %t71 = load i1, ptr %t59
  br i1 %t71, label %L212, label %L210  ; try the next choice while none has matched
L212:
  %t72 = add i8 0, 92
  %t73 = icmp eq i8 %t57, %t72
  %t74 = xor i1 %t73, 1
  %t75 = load i1, ptr %t59
  %t76 = and i1 %t75, %t74
  store i1 %t76, ptr %t59
  br label %L210
L210:
  %t77 = load i1, ptr %t59
  %t78 = xor i1 %t77, 1
  %t79 = xor i1 %t78, 1
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br label %Landthen_merge213
Landthen_merge213:
  br label %Landthen_done208
Landthen_done208:
  %t82 = phi i1 [ false, %Landthen_check209 ], [ %t81, %Landthen_merge213 ]
  %t83 = zext i1 %t82 to i8
  %t84 = icmp ne i8 %t83, 0
  br i1 %t84, label %L214, label %L215  ; the predicate decides / the domain goes on
L215:
  br label %L202
L214:
  br label %L205
L205:
  %t85 = icmp eq i64 %t43, %Symbol.last
  br i1 %t85, label %L206, label %L216  ; -> loop.exit / loop.inc
L216:
  %t86 = add nsw i64 %t43, 1
  store i64 %t86, ptr %t25
  br label %L204
L206:
  br label %L201
  ; -- the predicate decided the value before the domain ran out
L202:
  store i8 0, ptr %t24
  br label %L201
L201:
  %t87 = load i8, ptr %t24
  %t88 = icmp ne i8 %t87, 0
  br label %Landthen_merge217
Landthen_merge217:
  br label %Landthen_done199
Landthen_done199:
  %t89 = phi i1 [ false, %Landthen_check200 ], [ %t88, %Landthen_merge217 ]
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L218, label %L219  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L218:
  ; [sparrow-logs.adb:111:10]
  ; CALL Put
  ; apply Put (procedure)
  %t95 = load i32, ptr %last_s12187
  store i32 %t95, ptr %t94  ; copy-in
  %t96 = load {ptr, ptr}, ptr %text_s12188
  call void @sparrow__logs__put_s4114229120(ptr %into_s12186, ptr %t94, {ptr, ptr} %t96)
  %t97 = load i32, ptr %t94  ; copy-out
  %t100 = icmp sge i32 %t97, 0
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L221, label %L220, !prof !1
L220:
  br label %L222
L222:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t103)  ; bound check
  unreachable
L221:
  store i32 %t97, ptr %last_s12187  ; OUT param copy-back
  br label %L197
L219:
  ; -- ELSE branch
  ; [sparrow-logs.adb:113:10]
  ; CALL Put
  ; apply Put (procedure)
  %t107 = load i32, ptr %last_s12187
  store i32 %t107, ptr %t106  ; copy-in
  %t108 = add i8 0, 34
  %t111 = zext i8 %t108 to i32
  %t112 = icmp sge i32 %t111, 0
  %t113 = icmp sle i32 %t111, 255
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L224, label %L223, !prof !1
L223:
  br label %L222  ; bound check
L224:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12186, ptr %t106, i8 %t108)
  %t115 = load i32, ptr %t106  ; copy-out
  %t118 = icmp sge i32 %t115, 0
  %t119 = icmp sle i32 %t115, 2147483647
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L226, label %L225, !prof !1
L225:
  br label %L222  ; bound check
L226:
  store i32 %t115, ptr %last_s12187  ; OUT param copy-back
  ; [sparrow-logs.adb:114:10]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t124 = load i32, ptr %last_s12187
  store i32 %t124, ptr %t123  ; copy-in
  %t125 = load {ptr, ptr}, ptr %text_s12188
  call void @sparrow__logs__put_json_s4114229120(ptr %into_s12186, ptr %t123, {ptr, ptr} %t125)
  %t126 = load i32, ptr %t123  ; copy-out
  %t129 = icmp sge i32 %t126, 0
  %t130 = icmp sle i32 %t126, 2147483647
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L228, label %L227, !prof !1
L227:
  br label %L222  ; bound check
L228:
  store i32 %t126, ptr %last_s12187  ; OUT param copy-back
  ; [sparrow-logs.adb:115:10]
  ; CALL Put
  ; apply Put (procedure)
  %t135 = load i32, ptr %last_s12187
  store i32 %t135, ptr %t134  ; copy-in
  %t136 = add i8 0, 34
  %t139 = zext i8 %t136 to i32
  %t140 = icmp sge i32 %t139, 0
  %t141 = icmp sle i32 %t139, 255
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L230, label %L229, !prof !1
L229:
  br label %L222  ; bound check
L230:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12186, ptr %t134, i8 %t136)
  %t143 = load i32, ptr %t134  ; copy-out
  %t146 = icmp sge i32 %t143, 0
  %t147 = icmp sle i32 %t143, 2147483647
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L232, label %L231, !prof !1
L231:
  br label %L222  ; bound check
L232:
  store i32 %t143, ptr %last_s12187  ; OUT param copy-back
  br label %L197
  ; -- END IF
L197:
  ret void
}


; ============================================================
; PROCEDURE Put_Message
  ; [sparrow-logs.adb:120:4]
; ============================================================
define void @sparrow__logs__put_message_s4114229120(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, {ptr, ptr} %p2) {
entry:
  %text_s12194 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12380 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %t53 = alloca i32  ; copy-in/copy-out temp
  %t64 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L234, label %L233, !prof !1  ; stack extent probe
L233:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L234
L234:
  %into_s12192 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %last_s12193 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %text_s12194
  ; [sparrow-logs.adb:121:7]
  ; IF statement
  ; -- evaluate condition
  ; [sparrow-logs.adb:121:11]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-logs.adb:121:11]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12194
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
  br i1 %Symbol.none, label %L241, label %L238, !prof !5  ; -> loop.exit / loop.init
L238:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L239
L239:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12380  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12380  ; renamed address
  %t27 = load i8, ptr %t28
  %t29 = add i8 0, 32
  %t30 = icmp uge i8 %t27, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_check244
Landthen_check244:
  br i1 %t32, label %Landthen_right242, label %Landthen_done243
Landthen_right242:
  %t34 = load ptr, ptr %symbol__component_s12380  ; renamed address
  %t33 = load i8, ptr %t34
  %t36 = add i32 0, 127
  %t37 = icmp slt i32 %t36, 0
  br i1 %t37, label %L247, label %L245, !prof !0
L245:
  %t38 = icmp sgt i32 %t36, 255
  br i1 %t38, label %L247, label %L246, !prof !0
L247:
  br label %L248
L248:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; 'VAL
  unreachable
L246:
  %t40 = trunc i32 %t36 to i8
  %t41 = icmp ne i8 %t33, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Landthen_merge249
Landthen_merge249:
  br label %Landthen_done243
Landthen_done243:
  %t44 = phi i1 [ false, %Landthen_check244 ], [ %t43, %Landthen_merge249 ]
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L250, label %L251  ; the predicate decides / the domain goes on
L251:
  br label %L237
L250:
  br label %L240
L240:
  %t47 = icmp eq i64 %t25, %Symbol.last
  br i1 %t47, label %L241, label %L252  ; -> loop.exit / loop.inc
L252:
  %t48 = add nsw i64 %t25, 1
  store i64 %t48, ptr %t7
  br label %L239
L241:
  br label %L236
  ; -- the predicate decided the value before the domain ran out
L237:
  store i8 0, ptr %t6
  br label %L236
L236:
  %t49 = load i8, ptr %t6
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L253, label %L254  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L253:
  ; [sparrow-logs.adb:122:10]
  ; CALL Put
  ; apply Put (procedure)
  %t54 = load i32, ptr %last_s12193
  store i32 %t54, ptr %t53  ; copy-in
  %t55 = load {ptr, ptr}, ptr %text_s12194
  call void @sparrow__logs__put_s4114229120(ptr %into_s12192, ptr %t53, {ptr, ptr} %t55)
  %t56 = load i32, ptr %t53  ; copy-out
  %t59 = icmp sge i32 %t56, 0
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L256, label %L255, !prof !1
L255:
  br label %L248  ; bound check
L256:
  store i32 %t56, ptr %last_s12193  ; OUT param copy-back
  br label %L235
L254:
  ; -- ELSE branch
  ; [sparrow-logs.adb:124:10]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t65 = load i32, ptr %last_s12193
  store i32 %t65, ptr %t64  ; copy-in
  %t66 = load {ptr, ptr}, ptr %text_s12194
  call void @sparrow__logs__put_json_s4114229120(ptr %into_s12192, ptr %t64, {ptr, ptr} %t66)
  %t67 = load i32, ptr %t64  ; copy-out
  %t70 = icmp sge i32 %t67, 0
  %t71 = icmp sle i32 %t67, 2147483647
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L258, label %L257, !prof !1
L257:
  br label %L248  ; bound check
L258:
  store i32 %t67, ptr %last_s12193  ; OUT param copy-back
  br label %L235
  ; -- END IF
L235:
  ret void
}


; ============================================================
; FUNCTION Level_Name
  ; [sparrow-logs.adb:128:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__level_name_s2601744239(i8 %p0) inlinehint {
entry:
  %at_level_s12198 = alloca i8
  store i8 %p0, ptr %at_level_s12198
  ; [sparrow-logs.adb:129:7]
  ; RETURN from Level_Name
  ; [sparrow-logs.adb:129:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %at_level_s12198, !range !8
  ; -- dispatch 4 alternative(s): 4 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L262 [ i8 0, label %L263 i8 1, label %L264 i8 2, label %L265 i8 3, label %L266 ]
  ; -- CASE expression alternatives
L263:
  %t6 = getelementptr [5 x i8], ptr @.str9, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  br label %L267
L267:
  br label %L261
L264:
  %t9 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd16, 1
  br label %L268
L268:
  br label %L261
L265:
  %t12 = getelementptr [7 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd17, 1
  br label %L269
L269:
  br label %L261
L266:
  %t15 = getelementptr [5 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd18, 1
  br label %L270
L270:
  br label %L261
L262:
  br label %L271
L271:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; case expression: no alternative covers the selecting expression
  unreachable
L261:
  %t19 = phi {ptr, ptr} [ %fat, %L267 ], [ %fat.11, %L268 ], [ %fat.14, %L269 ], [ %fat.17, %L270 ]
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = mul i64 %t31, 1
  %a.block.bytes = add i64 %t32, 8  ; bounds and elements together
  %a.bounds.34 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.35 = getelementptr i8, ptr %a.bounds.34, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.34, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.35, ptr %a.data, i64 %t32, i1 false)
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %a.data.35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr %a.bounds.34, 1
  ret {ptr, ptr} %fat.37
}

  ; [sparrow-logs.adb:131:4]
  ; CONST Level_Columns : ptr
@sparrow__logs__level_columns = global [4 x [8 x i8]] zeroinitializer, align 4

; ============================================================
; FUNCTION Timestamp
  ; [sparrow-logs.adb:135:4]
; ============================================================
define i192 @sparrow__logs__timestamp_s3376723893() {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %now_s12201 = alloca i64
  %second_s12202 = alloca i64
  %millis_s12203 = alloca i32
  %t8 = alloca i64  ; copy-in/copy-out temp
  %t19 = alloca i192, align 8  ; the result came back as a value
  %t83 = alloca i192, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t104 = alloca [4 x i8]  ; array aggregate
  %a.bounds.slot.180 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L273, label %L272, !prof !1  ; stack extent probe
L272:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L273
L273:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:137:7]
  ; VAR Now : i64
  ; [sparrow-logs.adb:138:7]
  ; VAR Second : i64
  ; [sparrow-logs.adb:139:7]
  ; VAR Millis : i32
  ; [sparrow-logs.adb:141:7]
  ; CALL Read_Clock
  ; apply Read_Clock (procedure)
  %t9 = load i64, ptr %now_s12201
  store i64 %t9, ptr %t8  ; copy-in
  call void @sparrow__io__process__read_clock_s2454131600(ptr %t8)
  %t10 = load i64, ptr %t8  ; copy-out
  store i64 %t10, ptr %now_s12201  ; OUT param copy-back
  ; [sparrow-logs.adb:142:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i64, ptr %now_s12201
  %t12 = add i32 0, 0
  %t14 = sext i32 %t12 to i64
  %t13 = icmp slt i64 %t11, %t14
  %t15 = zext i1 %t13 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L275, label %L276  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L275:
  ; [sparrow-logs.adb:143:10]
  ; RETURN from Timestamp
  ; apply Rfc3339 (function)
  %t17 = load i64, ptr %now_s12201
  %t18 = call i192 @sparrow__times__rfc3339_s3411323312(i64 %t17)
  store i192 %t18, ptr %t19, align 8
  %t22 = sext i32 1 to i64
  %t23 = sext i32 24 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t30 = sext i32 1 to i64
  %t31 = sext i32 24 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 1 to i64
  %t37 = sext i32 24 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = sext i32 1 to i64
  %t43 = sext i32 24 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = icmp ne i64 %t41, 0
  %t49 = icmp ne i64 %t27, 0
  %t50 = or i1 %t48, %t49
  %t51 = icmp ne i64 %t35, %t47
  %t52 = and i1 %t51, %t50
  br i1 %t52, label %L277, label %L278, !prof !0
L277:
  br label %L279
L279:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; length check failed
  unreachable
L278:
  %t54 = load i192, ptr %t19, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i192 %t54
L276:
  br label %L274
  ; -- END IF
L274:
  ; [sparrow-logs.adb:145:7]
  ; ASSIGN Second :=
  ; apply Long (type conversion)
  %t56 = load i64, ptr %now_s12201
  %t57 = add i32 0, 1000000
  %t59 = sext i32 %t57 to i64
  %t58 = sdiv i64 %t56, %t59
  ; bound check omitted: the operands confine the value to Long
  ; bound check omitted: the operands confine the value to Long
  store i64 %t58, ptr %second_s12202  ; assignment
  ; [sparrow-logs.adb:146:7]
  ; ASSIGN Millis :=
  ; apply NATURAL (type conversion)
  %t61 = load i64, ptr %now_s12201
  %t62 = add i32 0, 1000000
  %t64 = sext i32 %t62 to i64
  %t65 = ashr i64 %t61, 63  ; all ones when the dividend is negative
  %t66 = xor i64 %t61, %t65  ; reflect a negative dividend
  %t67 = udiv i64 %t66, 1000000
  %t68 = xor i64 %t67, %t65  ; floor quotient
  %t69 = mul i64 %t68, 1000000
  %t63 = sub i64 %t61, %t69
  %t70 = add i32 0, 1000
  %t72 = sext i32 %t70 to i64
  %t71 = udiv i64 %t63, %t72
  ; bound check omitted: the operands confine the value to NATURAL
  %t73 = trunc i64 %t71 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t73, ptr %millis_s12203  ; assignment
  ; [sparrow-logs.adb:147:7]
  ; RETURN from Timestamp
  ; apply Rfc3339 (function)
  ; apply Rfc3339 (function)
  ; apply Unix_Microseconds (type conversion)
  %t75 = load i64, ptr %second_s12202
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  %t76 = add i32 0, 1000000
  %t78 = sext i32 %t76 to i64
  %t79 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t75, i64 %t78)
  %t80 = extractvalue {i64, i1} %t79, 0
  %t81 = extractvalue {i64, i1} %t79, 1
  br i1 %t81, label %L280, label %L281, !prof !0
L280:
  br label %L279  ; arithmetic overflow
L281:
  %t82 = call i192 @sparrow__times__rfc3339_s3411323312(i64 %t80)
  store i192 %t82, ptr %t83, align 8
  %t84 = add i32 0, 1
  %t85 = add i32 0, 20
  %t88 = icmp slt i32 %t84, 1
  %t89 = icmp sgt i32 %t84, 24
  %t90 = or i1 %t88, %t89
  %t91 = icmp slt i32 %t85, 1
  %t92 = or i1 %t90, %t91
  %t93 = icmp sgt i32 %t85, 24
  %t94 = or i1 %t92, %t93
  %t95 = icmp sle i32 %t84, %t85
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L282, label %L283, !prof !0
L282:
  br label %L279  ; slice bound outside array
L283:
  %t97 = sub i32 %t84, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t83, i32 %t97  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t84, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t85, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t106 = add i32 0, 48
  %t107 = load i32, ptr %millis_s12203, !range !9
  %t108 = add i32 0, 100
  %t109 = udiv i32 %t107, %t108
  %t111 = add nsw i32 %t106, %t109  ; wrapping here is erroneous or impossible
  %t112 = icmp slt i32 %t111, 0
  br i1 %t112, label %L286, label %L284, !prof !0
L284:
  %t113 = icmp sgt i32 %t111, 255
  br i1 %t113, label %L286, label %L285, !prof !0
L286:
  br label %L279  ; 'VAL
L285:
  %t114 = trunc i32 %t111 to i8
  %t117 = zext i8 %t114 to i32
  %t118 = icmp sge i32 %t117, 0
  %t119 = icmp sle i32 %t117, 255
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L288, label %L287, !prof !1
L287:
  br label %L279  ; bound check
L288:
  %t121 = getelementptr i8, ptr %t104, i32 0
  store i8 %t114, ptr %t121
  %t123 = add i32 0, 48
  %t124 = load i32, ptr %millis_s12203, !range !9
  %t125 = add i32 0, 10
  %t126 = udiv i32 %t124, %t125
  %t127 = add i32 0, 10
  %t128 = urem i32 %t126, %t127
  %t129 = icmp ne i32 %t128, 0
  %t130 = xor i32 %t128, %t127
  %t131 = icmp slt i32 %t130, 0
  %t132 = and i1 %t129, %t131
  %t133 = add i32 %t128, %t127
  %t134 = select i1 %t132, i32 %t133, i32 %t128
  %t136 = add nsw i32 %t123, %t134  ; wrapping here is erroneous or impossible
  %t137 = icmp slt i32 %t136, 0
  br i1 %t137, label %L291, label %L289, !prof !0
L289:
  %t138 = icmp sgt i32 %t136, 255
  br i1 %t138, label %L291, label %L290, !prof !0
L291:
  br label %L279  ; 'VAL
L290:
  %t139 = trunc i32 %t136 to i8
  %t142 = zext i8 %t139 to i32
  %t143 = icmp sge i32 %t142, 0
  %t144 = icmp sle i32 %t142, 255
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L293, label %L292, !prof !1
L292:
  br label %L279  ; bound check
L293:
  %t146 = getelementptr i8, ptr %t104, i32 1
  store i8 %t139, ptr %t146
  %t148 = add i32 0, 48
  %t149 = load i32, ptr %millis_s12203, !range !9
  %t150 = add i32 0, 10
  %t151 = urem i32 %t149, %t150
  %t152 = icmp ne i32 %t151, 0
  %t153 = xor i32 %t151, %t150
  %t154 = icmp slt i32 %t153, 0
  %t155 = and i1 %t152, %t154
  %t156 = add i32 %t151, %t150
  %t157 = select i1 %t155, i32 %t156, i32 %t151
  %t159 = add nsw i32 %t148, %t157  ; wrapping here is erroneous or impossible
  %t160 = icmp slt i32 %t159, 0
  br i1 %t160, label %L296, label %L294, !prof !0
L294:
  %t161 = icmp sgt i32 %t159, 255
  br i1 %t161, label %L296, label %L295, !prof !0
L296:
  br label %L279  ; 'VAL
L295:
  %t162 = trunc i32 %t159 to i8
  %t165 = zext i8 %t162 to i32
  %t166 = icmp sge i32 %t165, 0
  %t167 = icmp sle i32 %t165, 255
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L298, label %L297, !prof !1
L297:
  br label %L279  ; bound check
L298:
  %t169 = getelementptr i8, ptr %t104, i32 2
  store i8 %t162, ptr %t169
  %t170 = add i8 0, 90
  %t173 = zext i8 %t170 to i32
  %t174 = icmp sge i32 %t173, 0
  %t175 = icmp sle i32 %t173, 255
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L300, label %L299, !prof !1
L299:
  br label %L279  ; bound check
L300:
  %t177 = getelementptr i8, ptr %t104, i32 3
  store i8 %t170, ptr %t177
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.slot.180, i32 0
  store i32 1, ptr %a1.first.addr.181
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.slot.180, i32 1
  store i32 4, ptr %a1.last.addr.182
  %fat.data.183 = insertvalue {ptr, ptr} undef, ptr %t104, 0
  %fat.184 = insertvalue {ptr, ptr} %fat.data.183, ptr %a.bounds.slot.180, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.188
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.191 = extractvalue {ptr, ptr} %fat.184, 1
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.191, i32 0
  %a1.first.193 = load i32, ptr %a1.first.addr.192
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %a.bounds.191, i32 1
  %a1.last.195 = load i32, ptr %a1.last.addr.194
  %a.data.196 = extractvalue {ptr, ptr} %fat.184, 0
  %t197 = sext i32 %a1.first to i64
  %t198 = sext i32 %a1.last to i64
  %t199 = sub i64 %t198, %t197
  %t200 = add i64 %t199, 1
  %t201 = icmp sgt i64 %t197, %t198
  %t202 = select i1 %t201, i64 0, i64 %t200
  %t203 = sext i32 %a1.first.193 to i64
  %t204 = sext i32 %a1.last.195 to i64
  %t205 = sub i64 %t204, %t203
  %t206 = add i64 %t205, 1
  %t207 = icmp sgt i64 %t203, %t204
  %t208 = select i1 %t207, i64 0, i64 %t206
  %t209 = add i64 %t202, %t208
  %t210 = icmp eq i64 %t202, 0
  %t211 = select i1 %t210, i32 %a1.first.193, i32 %a1.first  ; result low (null-left → right's low)
  %t212 = sext i32 %t211 to i64
  %t213 = add i64 %t212, %t209
  %t214 = sub i64 %t213, 1  ; low + total_len - 1
  %t215 = sext i32 %a1.last.195 to i64
  %t216 = select i1 %t210, i64 %t215, i64 %t214  ; result high (null-left → right's high)
  %t217 = icmp ne i64 %t209, 0
  %t219 = sext i32 2147483647 to i64
  %t220 = icmp sgt i64 %t216, %t219
  %t221 = and i1 %t220, %t217  ; upper-bound check (non-null result)
  br i1 %t221, label %L301, label %L302, !prof !0
L301:
  br label %L279  ; catenation result upper bound exceeds index subtype
L302:
  %a.block.bytes = add i64 %t209, 8  ; bounds and elements together
  %a.bounds.223 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.224 = getelementptr i8, ptr %a.bounds.223, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.224, ptr %a.data, i64 %t202, i1 false)
  %t225 = getelementptr i8, ptr %a.data.224, i64 %t202
  call void @llvm.memcpy.p0.p0.i64(ptr %t225, ptr %a.data.196, i64 %t208, i1 false)
  %t226 = trunc i64 %t216 to i32
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  store i32 %t211, ptr %a1.first.addr.227
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  store i32 %t226, ptr %a1.last.addr.228
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %a.data.224, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr %a.bounds.223, 1
  %t233 = sext i32 1 to i64
  %t234 = sext i32 24 to i64
  %t235 = sub i64 %t234, %t233
  %t236 = add i64 %t235, 1
  %t237 = icmp sgt i64 %t233, %t234
  %t238 = select i1 %t237, i64 0, i64 %t236
  %a.bounds.239 = extractvalue {ptr, ptr} %fat.230, 1
  %a1.first.addr.240 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.241 = load i32, ptr %a1.first.addr.240
  %a1.last.addr.242 = getelementptr inbounds i32, ptr %a.bounds.239, i32 1
  %a1.last.243 = load i32, ptr %a1.last.addr.242
  %t244 = sext i32 %a1.first.241 to i64
  %t245 = sext i32 %a1.last.243 to i64
  %t246 = sub i64 %t245, %t244
  %t247 = add i64 %t246, 1
  %t248 = icmp sgt i64 %t244, %t245
  %t249 = select i1 %t248, i64 0, i64 %t247
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.239, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = sext i32 %a1.first.251 to i64
  %t255 = sext i32 %a1.last.253 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %t260 = sext i32 1 to i64
  %t261 = sext i32 24 to i64
  %t262 = sub i64 %t261, %t260
  %t263 = add i64 %t262, 1
  %t264 = icmp sgt i64 %t260, %t261
  %t265 = select i1 %t264, i64 0, i64 %t263
  %t266 = icmp ne i64 %t259, 0
  %t267 = icmp ne i64 %t238, 0
  %t268 = or i1 %t266, %t267
  %t269 = icmp ne i64 %t249, %t265
  %t270 = and i1 %t269, %t268
  br i1 %t270, label %L303, label %L304, !prof !0
L303:
  br label %L279  ; length check failed
L304:
  %t271 = extractvalue {ptr, ptr} %fat.230, 0
  %t272 = load i192, ptr %t271, align 1  ; the result travels in registers
  %ss.mark.held.273 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.273)  ; leaving every secondary stack master
  ret i192 %t272
}


; ============================================================
; PROCEDURE Format_Into
  ; [sparrow-logs.adb:151:4]
; ============================================================
define void @sparrow__logs__format_into_s4290586569(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, i8 %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) {
entry:
  %at_level_s12207 = alloca i8
  %message_s12208 = alloca {ptr, ptr}
  %details_s12209 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %items__renamed_addr_s12210 = alloca ptr  ; renamed address slot
  %t25 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %as_json_s12212 = alloca i8, align 4
  %position_s12213 = alloca i32
  %t56 = alloca i32  ; copy-in/copy-out temp
  %t69 = alloca i32  ; copy-in/copy-out temp
  %t72 = alloca i192, align 8  ; the result came back as a value
  %t83 = alloca i32  ; copy-in/copy-out temp
  %t96 = alloca i32  ; copy-in/copy-out temp
  %t108 = alloca i32  ; copy-in/copy-out temp
  %t121 = alloca i32  ; copy-in/copy-out temp
  %t132 = alloca i32  ; copy-in/copy-out temp
  %t149 = alloca i32  ; copy-in/copy-out temp
  %t152 = alloca i192, align 8  ; the result came back as a value
  %t163 = alloca i32  ; copy-in/copy-out temp
  %t180 = alloca i32  ; copy-in/copy-out temp
  %t197 = alloca i32  ; copy-in/copy-out temp
  %name_last_s12214 = alloca i32
  %value_last_s12215 = alloca i32
  %name__renamed_addr_s12216 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t422 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %kind_s12218 = alloca i8, align 2
  %value__renamed_addr_s12219 = alloca ptr  ; renamed address slot
  %a.bounds.slot.477 = alloca [2 x i32]  ; bounds for 1 dims
  %t482 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %t487 = alloca i32  ; copy-in/copy-out temp
  %t500 = alloca i32  ; copy-in/copy-out temp
  %t512 = alloca i32  ; copy-in/copy-out temp
  %t530 = alloca i32  ; copy-in/copy-out temp
  %t547 = alloca i32  ; copy-in/copy-out temp
  %t559 = alloca i32  ; copy-in/copy-out temp
  %t576 = alloca i32  ; copy-in/copy-out temp
  %t588 = alloca i32  ; copy-in/copy-out temp
  %t605 = alloca i32  ; copy-in/copy-out temp
  %t617 = alloca i32  ; copy-in/copy-out temp
  %t639 = alloca i32  ; copy-in/copy-out temp
  %t651 = alloca i32  ; copy-in/copy-out temp
  %t677 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L306, label %L305, !prof !1  ; stack extent probe
L305:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L306
L306:
  %into_s12205 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %last_s12206 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %at_level_s12207
  store {ptr, ptr} %p3, ptr %message_s12208
  store {ptr, ptr} %p4, ptr %details_s12209
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; apply Str (type conversion)
  %t7 = load {ptr, ptr}, ptr %details_s12209
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp sle i32 %a1.first, %a1.last
  %t16 = icmp slt i32 %a1.first, 1
  %t17 = icmp sgt i32 %a1.first, 2147483647
  %t18 = or i1 %t16, %t17  ; low bound outside index subtype
  %t19 = icmp slt i32 %a1.last, 1
  %t20 = icmp sgt i32 %a1.last, 2147483647
  %t21 = or i1 %t19, %t20  ; high bound outside index subtype
  %t22 = or i1 %t18, %t21
  %t23 = and i1 %t15, %t22  ; non-null dim bound outside index subtype
  br i1 %t23, label %L307, label %L308, !prof !0
L307:
  br label %L309
L309:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; array bound outside target index subtype
  unreachable
L308:
  store {ptr, ptr} %t7, ptr %t25
  store ptr %t25, ptr %items__renamed_addr_s12210
  ; [sparrow-logs.adb:159:7]
  ; CONST As_Json : i8
  %t26 = load atomic volatile i8, ptr @sparrow__logs__style_now seq_cst, align 1
  %t28 = icmp eq i8 %t26, 1
  %t29 = zext i1 %t28 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t29, ptr %as_json_s12212
  ; [sparrow-logs.adb:160:7]
  ; VAR Position : i32
  %t31 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat = load {ptr, ptr}, ptr %t31
  %a.bounds.33 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  store i32 %a1.first.35, ptr %position_s12213
  ; [sparrow-logs.adb:162:7]
  ; ASSIGN Last :=
  %t37 = load {ptr, ptr}, ptr %into_s12205
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %t41 = add i32 0, 1
  %t43 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L310, label %L311, !prof !0
L310:
  br label %L309  ; arithmetic overflow
L311:
  %t49 = icmp sge i32 %t44, 0
  %t50 = icmp sle i32 %t44, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L313, label %L312, !prof !1
L312:
  br label %L309  ; bound check
L313:
  store i32 %t44, ptr %last_s12206  ; assignment
  ; [sparrow-logs.adb:163:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %as_json_s12212, !range !7
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L315, label %L316  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L315:
  ; [sparrow-logs.adb:164:10]
  ; CALL Put
  ; apply Put (procedure)
  %t57 = load i32, ptr %last_s12206
  store i32 %t57, ptr %t56  ; copy-in
  %t58 = getelementptr [9 x i8], ptr @.str13, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t56, {ptr, ptr} %fat.60)
  %t61 = load i32, ptr %t56  ; copy-out
  %t64 = icmp sge i32 %t61, 0
  %t65 = icmp sle i32 %t61, 2147483647
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L318, label %L317, !prof !1
L317:
  br label %L309  ; bound check
L318:
  store i32 %t61, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:165:10]
  ; CALL Put
  ; apply Put (procedure)
  %t70 = load i32, ptr %last_s12206
  store i32 %t70, ptr %t69  ; copy-in
  %t71 = call i192 @sparrow__logs__timestamp_s3376723893()
  store i192 %t71, ptr %t72, align 8
  %fat.data.73 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.74 = insertvalue {ptr, ptr} %fat.data.73, ptr @.bnd20, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t69, {ptr, ptr} %fat.74)
  %t75 = load i32, ptr %t69  ; copy-out
  %t78 = icmp sge i32 %t75, 0
  %t79 = icmp sle i32 %t75, 2147483647
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L320, label %L319, !prof !1
L319:
  br label %L309  ; bound check
L320:
  store i32 %t75, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:166:10]
  ; CALL Put
  ; apply Put (procedure)
  %t84 = load i32, ptr %last_s12206
  store i32 %t84, ptr %t83  ; copy-in
  %t85 = getelementptr [11 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t85, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr @.bnd21, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t83, {ptr, ptr} %fat.87)
  %t88 = load i32, ptr %t83  ; copy-out
  %t91 = icmp sge i32 %t88, 0
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L322, label %L321, !prof !1
L321:
  br label %L309  ; bound check
L322:
  store i32 %t88, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:167:10]
  ; CALL Put
  ; apply Put (procedure)
  %t97 = load i32, ptr %last_s12206
  store i32 %t97, ptr %t96  ; copy-in
  ; apply Level_Name (function)
  %t98 = load i8, ptr %at_level_s12207, !range !8
  %t99 = call {ptr, ptr} @sparrow__logs__level_name_s2601744239(i8 %t98)
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t96, {ptr, ptr} %t99)
  %t100 = load i32, ptr %t96  ; copy-out
  %t103 = icmp sge i32 %t100, 0
  %t104 = icmp sle i32 %t100, 2147483647
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L324, label %L323, !prof !1
L323:
  br label %L309  ; bound check
L324:
  store i32 %t100, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:168:10]
  ; CALL Put
  ; apply Put (procedure)
  %t109 = load i32, ptr %last_s12206
  store i32 %t109, ptr %t108  ; copy-in
  %t110 = getelementptr [13 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %t110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd22, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t108, {ptr, ptr} %fat.112)
  %t113 = load i32, ptr %t108  ; copy-out
  %t116 = icmp sge i32 %t113, 0
  %t117 = icmp sle i32 %t113, 2147483647
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L326, label %L325, !prof !1
L325:
  br label %L309  ; bound check
L326:
  store i32 %t113, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:169:10]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t122 = load i32, ptr %last_s12206
  store i32 %t122, ptr %t121  ; copy-in
  %t123 = load {ptr, ptr}, ptr %message_s12208
  call void @sparrow__logs__put_json_s4114229120(ptr %into_s12205, ptr %t121, {ptr, ptr} %t123)
  %t124 = load i32, ptr %t121  ; copy-out
  %t127 = icmp sge i32 %t124, 0
  %t128 = icmp sle i32 %t124, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L328, label %L327, !prof !1
L327:
  br label %L309  ; bound check
L328:
  store i32 %t124, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:170:10]
  ; CALL Put
  ; apply Put (procedure)
  %t133 = load i32, ptr %last_s12206
  store i32 %t133, ptr %t132  ; copy-in
  %t134 = add i8 0, 34
  %t137 = zext i8 %t134 to i32
  %t138 = icmp sge i32 %t137, 0
  %t139 = icmp sle i32 %t137, 255
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L330, label %L329, !prof !1
L329:
  br label %L309  ; bound check
L330:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t132, i8 %t134)
  %t141 = load i32, ptr %t132  ; copy-out
  %t144 = icmp sge i32 %t141, 0
  %t145 = icmp sle i32 %t141, 2147483647
  %t146 = and i1 %t144, %t145
  br i1 %t146, label %L332, label %L331, !prof !1
L331:
  br label %L309  ; bound check
L332:
  store i32 %t141, ptr %last_s12206  ; OUT param copy-back
  br label %L314
L316:
  ; -- ELSE branch
  ; [sparrow-logs.adb:172:10]
  ; CALL Put
  ; apply Put (procedure)
  %t150 = load i32, ptr %last_s12206
  store i32 %t150, ptr %t149  ; copy-in
  %t151 = call i192 @sparrow__logs__timestamp_s3376723893()
  store i192 %t151, ptr %t152, align 8
  %fat.data.153 = insertvalue {ptr, ptr} undef, ptr %t152, 0
  %fat.154 = insertvalue {ptr, ptr} %fat.data.153, ptr @.bnd23, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t149, {ptr, ptr} %fat.154)
  %t155 = load i32, ptr %t149  ; copy-out
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L334, label %L333, !prof !1
L333:
  br label %L309  ; bound check
L334:
  store i32 %t155, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:173:10]
  ; CALL Put
  ; apply Put (procedure)
  %t164 = load i32, ptr %last_s12206
  store i32 %t164, ptr %t163  ; copy-in
  %t165 = add i8 0, 32
  %t168 = zext i8 %t165 to i32
  %t169 = icmp sge i32 %t168, 0
  %t170 = icmp sle i32 %t168, 255
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L336, label %L335, !prof !1
L335:
  br label %L309  ; bound check
L336:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t163, i8 %t165)
  %t172 = load i32, ptr %t163  ; copy-out
  %t175 = icmp sge i32 %t172, 0
  %t176 = icmp sle i32 %t172, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L338, label %L337, !prof !1
L337:
  br label %L309  ; bound check
L338:
  store i32 %t172, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:174:10]
  ; CALL Put
  ; apply Put (procedure)
  %t181 = load i32, ptr %last_s12206
  store i32 %t181, ptr %t180  ; copy-in
  ; apply Level_Columns (symbol)
  %t183 = load i8, ptr %at_level_s12207, !range !8
  %t184 = sext i8 %t183 to i32
  %t185 = zext i32 %t184 to i64
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr @sparrow__logs__level_columns, i64 %t185  ; &A (I) (composite component)
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %a.elt.addr, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr @.bnd24, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t180, {ptr, ptr} %fat.188)
  %t189 = load i32, ptr %t180  ; copy-out
  %t192 = icmp sge i32 %t189, 0
  %t193 = icmp sle i32 %t189, 2147483647
  %t194 = and i1 %t192, %t193
  br i1 %t194, label %L340, label %L339, !prof !1
L339:
  br label %L309  ; bound check
L340:
  store i32 %t189, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:175:10]
  ; CALL Put_Message
  ; apply Put_Message (procedure)
  %t198 = load i32, ptr %last_s12206
  store i32 %t198, ptr %t197  ; copy-in
  %t199 = load {ptr, ptr}, ptr %message_s12208
  call void @sparrow__logs__put_message_s4114229120(ptr %into_s12205, ptr %t197, {ptr, ptr} %t199)
  %t200 = load i32, ptr %t197  ; copy-out
  %t203 = icmp sge i32 %t200, 0
  %t204 = icmp sle i32 %t200, 2147483647
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L342, label %L341, !prof !1
L341:
  br label %L309  ; bound check
L342:
  store i32 %t200, ptr %last_s12206  ; OUT param copy-back
  br label %L314
  ; -- END IF
L314:
  ; [sparrow-logs.adb:179:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L343
  ; -- loop header (L343)
L343:
  ; -- WHILE condition
  %t207 = load i32, ptr %position_s12213, !range !9
  %t209 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.210 = load {ptr, ptr}, ptr %t209
  %a.bounds.211 = extractvalue {ptr, ptr} %fat.210, 1
  %a1.last.addr.212 = getelementptr inbounds i32, ptr %a.bounds.211, i32 1
  %a1.last.213 = load i32, ptr %a1.last.addr.212
  %t214 = icmp sle i32 %t207, %a1.last.213
  %t215 = zext i1 %t214 to i8
  %t216 = icmp ne i8 %t215, 0
  br label %Landthen_check348
Landthen_check348:
  br i1 %t216, label %Landthen_right346, label %Landthen_done347
Landthen_right346:
  ; apply Items (symbol)
  %t217 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.218 = load {ptr, ptr}, ptr %t217
  %a.data = extractvalue {ptr, ptr} %fat.218, 0
  %a.bounds.220 = extractvalue {ptr, ptr} %fat.218, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = load i32, ptr %position_s12213, !range !9
  %a.last = sext i32 %t225 to i64
  %t227 = sext i32 %a1.first.222 to i64
  %t228 = sext i32 %a1.last.224 to i64
  %index.offset = sub i64 %a.last, %t227  ; index - first
  %t230 = sub i64 %t228, %t227
  %t231 = add i64 %t230, 1
  %t232 = icmp slt i64 %t231, 1
  %index.room = select i1 %t232, i64 0, i64 %t231  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L349, label %L350, !prof !0
L349:
  br label %L309  ; index check failed
L350:
  %t235 = sext i32 %t225 to i64
  %t236 = sext i32 %a1.first.222 to i64
  %elt.offset = sub nsw i64 %t235, %t236  ; index - A'FIRST
  %a.elt.addr.238 = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.238  ; A (I)
  %t241 = icmp eq i8 %a.elt, 1
  %t242 = zext i1 %t241 to i8
  %t243 = icmp ne i8 %t242, 0
  br label %Landthen_merge351
Landthen_merge351:
  br label %Landthen_done347
Landthen_done347:
  %t244 = phi i1 [ false, %Landthen_check348 ], [ %t243, %Landthen_merge351 ]
  %t245 = zext i1 %t244 to i8
  %t246 = icmp ne i8 %t245, 0
  br i1 %t246, label %L344, label %L345  ; WHILE cond -> body/exit
  ; -- loop body (L344)
L344:
  ; [sparrow-logs.adb:180:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-logs.adb:181:13]
  ; VAR Name_Last : i32
  %t247 = load i32, ptr %position_s12213, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t247, ptr %name_last_s12214
  ; [sparrow-logs.adb:182:13]
  ; VAR Value_Last : i32
  ; [sparrow-logs.adb:184:13]
  ; LOOP (anonymous)
  %iteration.mark.248 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L352
  ; -- loop header (L352)
L352:
  ; -- WHILE condition
  %t249 = load i32, ptr %name_last_s12214, !range !9
  %t251 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.252 = load {ptr, ptr}, ptr %t251
  %a.bounds.253 = extractvalue {ptr, ptr} %fat.252, 1
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %a.bounds.253, i32 1
  %a1.last.255 = load i32, ptr %a1.last.addr.254
  %t256 = icmp slt i32 %t249, %a1.last.255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br label %Landthen_check357
Landthen_check357:
  br i1 %t258, label %Landthen_right355, label %Landthen_done356
Landthen_right355:
  ; apply Items (symbol)
  %t259 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.260 = load {ptr, ptr}, ptr %t259
  %a.data.261 = extractvalue {ptr, ptr} %fat.260, 0
  %a.bounds.262 = extractvalue {ptr, ptr} %fat.260, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t267 = load i32, ptr %name_last_s12214, !range !9
  %t268 = add i32 0, 1
  %t270 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t267, i32 %t268)
  %t271 = extractvalue {i32, i1} %t270, 0
  %t272 = extractvalue {i32, i1} %t270, 1
  br i1 %t272, label %L358, label %L359, !prof !0
L358:
  br label %L309  ; arithmetic overflow
L359:
  %a.last.273 = sext i32 %t271 to i64
  %t274 = sext i32 %a1.first.264 to i64
  %t275 = sext i32 %a1.last.266 to i64
  %index.offset.276 = sub i64 %a.last.273, %t274  ; index - first
  %t277 = sub i64 %t275, %t274
  %t278 = add i64 %t277, 1
  %t279 = icmp slt i64 %t278, 1
  %index.room.280 = select i1 %t279, i64 0, i64 %t278  ; the elements
  %index.outside.281 = icmp uge i64 %index.offset.276, %index.room.280
  br i1 %index.outside.281, label %L360, label %L361, !prof !0
L360:
  br label %L309  ; index check failed
L361:
  %t282 = sext i32 %t271 to i64
  %t283 = sext i32 %a1.first.264 to i64
  %elt.offset.284 = sub nsw i64 %t282, %t283  ; index - A'FIRST
  %a.elt.addr.285 = getelementptr inbounds i8, ptr %a.data.261, i64 %elt.offset.284  ; &A (I)
  %a.elt.286 = load i8, ptr %a.elt.addr.285  ; A (I)
  %t288 = icmp ne i8 %a.elt.286, 2
  %t289 = zext i1 %t288 to i8
  %t290 = icmp ne i8 %t289, 0
  br label %Landthen_merge362
Landthen_merge362:
  br label %Landthen_done356
Landthen_done356:
  %t291 = phi i1 [ false, %Landthen_check357 ], [ %t290, %Landthen_merge362 ]
  %t292 = zext i1 %t291 to i8
  %t293 = icmp ne i8 %t292, 0
  br i1 %t293, label %L353, label %L354  ; WHILE cond -> body/exit
  ; -- loop body (L353)
L353:
  ; [sparrow-logs.adb:185:16]
  ; ASSIGN Name_Last :=
  %t294 = load i32, ptr %name_last_s12214, !range !9
  %t295 = add i32 0, 1
  %t297 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t294, i32 %t295)
  %t298 = extractvalue {i32, i1} %t297, 0
  %t299 = extractvalue {i32, i1} %t297, 1
  br i1 %t299, label %L363, label %L364, !prof !0
L363:
  br label %L309  ; arithmetic overflow
L364:
  %t303 = icmp sge i32 %t298, 0
  %t304 = icmp sle i32 %t298, 2147483647
  %t305 = and i1 %t303, %t304
  br i1 %t305, label %L366, label %L365, !prof !1
L365:
  br label %L309  ; bound check
L366:
  store i32 %t298, ptr %name_last_s12214  ; assignment
  ; -- back to loop header
  br label %L352
  ; -- END LOOP (L354)
L354:
  ; [sparrow-logs.adb:187:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t306 = load i32, ptr %name_last_s12214, !range !9
  %t307 = add i32 0, 2
  %t309 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t306, i32 %t307)
  %t310 = extractvalue {i32, i1} %t309, 0
  %t311 = extractvalue {i32, i1} %t309, 1
  br i1 %t311, label %L367, label %L368, !prof !0
L367:
  br label %L309  ; arithmetic overflow
L368:
  %t313 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.314 = load {ptr, ptr}, ptr %t313
  %a.bounds.315 = extractvalue {ptr, ptr} %fat.314, 1
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.315, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %t318 = icmp sgt i32 %t310, %a1.last.317
  %t319 = zext i1 %t318 to i8
  %t320 = icmp ne i8 %t319, 0
  br i1 %t320, label %L370, label %L369
L370:
  br label %L345
L369:
  ; [sparrow-logs.adb:188:13]
  ; ASSIGN Value_Last :=
  %t321 = load i32, ptr %name_last_s12214, !range !9
  %t322 = add i32 0, 2
  %t324 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t321, i32 %t322)
  %t325 = extractvalue {i32, i1} %t324, 0
  %t326 = extractvalue {i32, i1} %t324, 1
  br i1 %t326, label %L371, label %L372, !prof !0
L371:
  br label %L309  ; arithmetic overflow
L372:
  %t330 = icmp sge i32 %t325, 0
  %t331 = icmp sle i32 %t325, 2147483647
  %t332 = and i1 %t330, %t331
  br i1 %t332, label %L374, label %L373, !prof !1
L373:
  br label %L309  ; bound check
L374:
  store i32 %t325, ptr %value_last_s12215  ; assignment
  ; [sparrow-logs.adb:189:13]
  ; LOOP (anonymous)
  %iteration.mark.333 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L375
  ; -- loop header (L375)
L375:
  ; -- WHILE condition
  %t334 = load i32, ptr %value_last_s12215, !range !9
  %t336 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.337 = load {ptr, ptr}, ptr %t336
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.337, 1
  %a1.last.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.340 = load i32, ptr %a1.last.addr.339
  %t341 = icmp slt i32 %t334, %a1.last.340
  %t342 = zext i1 %t341 to i8
  %t343 = icmp ne i8 %t342, 0
  br label %Landthen_check380
Landthen_check380:
  br i1 %t343, label %Landthen_right378, label %Landthen_done379
Landthen_right378:
  ; apply Items (symbol)
  %t344 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.345 = load {ptr, ptr}, ptr %t344
  %a.data.346 = extractvalue {ptr, ptr} %fat.345, 0
  %a.bounds.347 = extractvalue {ptr, ptr} %fat.345, 1
  %a1.first.addr.348 = getelementptr inbounds i32, ptr %a.bounds.347, i32 0
  %a1.first.349 = load i32, ptr %a1.first.addr.348
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.347, i32 1
  %a1.last.351 = load i32, ptr %a1.last.addr.350
  %t352 = load i32, ptr %value_last_s12215, !range !9
  %t353 = add i32 0, 1
  %t355 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t352, i32 %t353)
  %t356 = extractvalue {i32, i1} %t355, 0
  %t357 = extractvalue {i32, i1} %t355, 1
  br i1 %t357, label %L381, label %L382, !prof !0
L381:
  br label %L309  ; arithmetic overflow
L382:
  %a.last.358 = sext i32 %t356 to i64
  %t359 = sext i32 %a1.first.349 to i64
  %t360 = sext i32 %a1.last.351 to i64
  %index.offset.361 = sub i64 %a.last.358, %t359  ; index - first
  %t362 = sub i64 %t360, %t359
  %t363 = add i64 %t362, 1
  %t364 = icmp slt i64 %t363, 1
  %index.room.365 = select i1 %t364, i64 0, i64 %t363  ; the elements
  %index.outside.366 = icmp uge i64 %index.offset.361, %index.room.365
  br i1 %index.outside.366, label %L383, label %L384, !prof !0
L383:
  br label %L309  ; index check failed
L384:
  %t367 = sext i32 %t356 to i64
  %t368 = sext i32 %a1.first.349 to i64
  %elt.offset.369 = sub nsw i64 %t367, %t368  ; index - A'FIRST
  %a.elt.addr.370 = getelementptr inbounds i8, ptr %a.data.346, i64 %elt.offset.369  ; &A (I)
  %a.elt.371 = load i8, ptr %a.elt.addr.370  ; A (I)
  %t373 = icmp ne i8 %a.elt.371, 1
  %t374 = zext i1 %t373 to i8
  %t375 = icmp ne i8 %t374, 0
  br label %Landthen_merge385
Landthen_merge385:
  br label %Landthen_done379
Landthen_done379:
  %t376 = phi i1 [ false, %Landthen_check380 ], [ %t375, %Landthen_merge385 ]
  %t377 = zext i1 %t376 to i8
  %t378 = icmp ne i8 %t377, 0
  br i1 %t378, label %L376, label %L377  ; WHILE cond -> body/exit
  ; -- loop body (L376)
L376:
  ; [sparrow-logs.adb:190:16]
  ; ASSIGN Value_Last :=
  %t379 = load i32, ptr %value_last_s12215, !range !9
  %t380 = add i32 0, 1
  %t382 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t379, i32 %t380)
  %t383 = extractvalue {i32, i1} %t382, 0
  %t384 = extractvalue {i32, i1} %t382, 1
  br i1 %t384, label %L386, label %L387, !prof !0
L386:
  br label %L309  ; arithmetic overflow
L387:
  %t388 = icmp sge i32 %t383, 0
  %t389 = icmp sle i32 %t383, 2147483647
  %t390 = and i1 %t388, %t389
  br i1 %t390, label %L389, label %L388, !prof !1
L388:
  br label %L309  ; bound check
L389:
  store i32 %t383, ptr %value_last_s12215  ; assignment
  ; -- back to loop header
  br label %L375
  ; -- END LOOP (L377)
L377:
  ; [sparrow-logs.adb:192:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; apply Items (symbol)
  %t391 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.392 = load {ptr, ptr}, ptr %t391
  %a.data.393 = extractvalue {ptr, ptr} %fat.392, 0
  %a.bounds.394 = extractvalue {ptr, ptr} %fat.392, 1
  %a1.first.addr.395 = getelementptr inbounds i32, ptr %a.bounds.394, i32 0
  %a1.first.396 = load i32, ptr %a1.first.addr.395
  %a1.last.addr.397 = getelementptr inbounds i32, ptr %a.bounds.394, i32 1
  %a1.last.398 = load i32, ptr %a1.last.addr.397
  %t399 = load i32, ptr %position_s12213, !range !9
  %t400 = add i32 0, 1
  %t402 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t399, i32 %t400)
  %t403 = extractvalue {i32, i1} %t402, 0
  %t404 = extractvalue {i32, i1} %t402, 1
  br i1 %t404, label %L390, label %L391, !prof !0
L390:
  br label %L309  ; arithmetic overflow
L391:
  %t405 = load i32, ptr %name_last_s12214, !range !9
  %t406 = icmp slt i32 %t403, %a1.first.396
  %t407 = icmp sgt i32 %t403, %a1.last.398
  %t408 = or i1 %t406, %t407
  %t409 = icmp slt i32 %t405, %a1.first.396
  %t410 = or i1 %t408, %t409
  %t411 = icmp sgt i32 %t405, %a1.last.398
  %t412 = or i1 %t410, %t411
  %t413 = icmp sle i32 %t403, %t405
  %t414 = and i1 %t412, %t413
  br i1 %t414, label %L392, label %L393, !prof !0
L392:
  br label %L309  ; slice bound outside array
L393:
  %t415 = sub i32 %t403, %a1.first.396
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.393, i32 %t415  ; &A (slice'FIRST)
  %a1.first.addr.418 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t403, ptr %a1.first.addr.418
  %a1.last.addr.419 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t405, ptr %a1.last.addr.419
  %fat.data.420 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.421 = insertvalue {ptr, ptr} %fat.data.420, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.421, ptr %t422
  store ptr %t422, ptr %name__renamed_addr_s12216
  ; [sparrow-logs.adb:194:16]
  ; CONST Kind : i8
  ; apply Items (symbol)
  %t423 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.424 = load {ptr, ptr}, ptr %t423
  %a.data.425 = extractvalue {ptr, ptr} %fat.424, 0
  %a.bounds.426 = extractvalue {ptr, ptr} %fat.424, 1
  %a1.first.addr.427 = getelementptr inbounds i32, ptr %a.bounds.426, i32 0
  %a1.first.428 = load i32, ptr %a1.first.addr.427
  %a1.last.addr.429 = getelementptr inbounds i32, ptr %a.bounds.426, i32 1
  %a1.last.430 = load i32, ptr %a1.last.addr.429
  %t431 = load i32, ptr %name_last_s12214, !range !9
  %t432 = add i32 0, 2
  %t434 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t431, i32 %t432)
  %t435 = extractvalue {i32, i1} %t434, 0
  %t436 = extractvalue {i32, i1} %t434, 1
  br i1 %t436, label %L394, label %L395, !prof !0
L394:
  br label %L309  ; arithmetic overflow
L395:
  %a.last.437 = sext i32 %t435 to i64
  %t438 = sext i32 %a1.first.428 to i64
  %t439 = sext i32 %a1.last.430 to i64
  %index.offset.440 = sub i64 %a.last.437, %t438  ; index - first
  %t441 = sub i64 %t439, %t438
  %t442 = add i64 %t441, 1
  %t443 = icmp slt i64 %t442, 1
  %index.room.444 = select i1 %t443, i64 0, i64 %t442  ; the elements
  %index.outside.445 = icmp uge i64 %index.offset.440, %index.room.444
  br i1 %index.outside.445, label %L396, label %L397, !prof !0
L396:
  br label %L309  ; index check failed
L397:
  %t446 = sext i32 %t435 to i64
  %t447 = sext i32 %a1.first.428 to i64
  %elt.offset.448 = sub nsw i64 %t446, %t447  ; index - A'FIRST
  %a.elt.addr.449 = getelementptr inbounds i8, ptr %a.data.425, i64 %elt.offset.448  ; &A (I)
  %a.elt.450 = load i8, ptr %a.elt.addr.449  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.450, ptr %kind_s12218
  ; apply Items (symbol)
  %t451 = load ptr, ptr %items__renamed_addr_s12210  ; renamed address
  %fat.452 = load {ptr, ptr}, ptr %t451
  %a.data.453 = extractvalue {ptr, ptr} %fat.452, 0
  %a.bounds.454 = extractvalue {ptr, ptr} %fat.452, 1
  %a1.first.addr.455 = getelementptr inbounds i32, ptr %a.bounds.454, i32 0
  %a1.first.456 = load i32, ptr %a1.first.addr.455
  %a1.last.addr.457 = getelementptr inbounds i32, ptr %a.bounds.454, i32 1
  %a1.last.458 = load i32, ptr %a1.last.addr.457
  %t459 = load i32, ptr %name_last_s12214, !range !9
  %t460 = add i32 0, 3
  %t462 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t459, i32 %t460)
  %t463 = extractvalue {i32, i1} %t462, 0
  %t464 = extractvalue {i32, i1} %t462, 1
  br i1 %t464, label %L398, label %L399, !prof !0
L398:
  br label %L309  ; arithmetic overflow
L399:
  %t465 = load i32, ptr %value_last_s12215, !range !9
  %t466 = icmp slt i32 %t463, %a1.first.456
  %t467 = icmp sgt i32 %t463, %a1.last.458
  %t468 = or i1 %t466, %t467
  %t469 = icmp slt i32 %t465, %a1.first.456
  %t470 = or i1 %t468, %t469
  %t471 = icmp sgt i32 %t465, %a1.last.458
  %t472 = or i1 %t470, %t471
  %t473 = icmp sle i32 %t463, %t465
  %t474 = and i1 %t472, %t473
  br i1 %t474, label %L400, label %L401, !prof !0
L400:
  br label %L309  ; slice bound outside array
L401:
  %t475 = sub i32 %t463, %a1.first.456
  %slice.data.476 = getelementptr inbounds [1 x i8], ptr %a.data.453, i32 %t475  ; &A (slice'FIRST)
  %a1.first.addr.478 = getelementptr inbounds i32, ptr %a.bounds.slot.477, i32 0
  store i32 %t463, ptr %a1.first.addr.478
  %a1.last.addr.479 = getelementptr inbounds i32, ptr %a.bounds.slot.477, i32 1
  store i32 %t465, ptr %a1.last.addr.479
  %fat.data.480 = insertvalue {ptr, ptr} undef, ptr %slice.data.476, 0
  %fat.481 = insertvalue {ptr, ptr} %fat.data.480, ptr %a.bounds.slot.477, 1
  store {ptr, ptr} %fat.481, ptr %t482
  store ptr %t482, ptr %value__renamed_addr_s12219
  ; [sparrow-logs.adb:197:16]
  ; IF statement
  ; -- evaluate condition
  %t483 = load i8, ptr %as_json_s12212, !range !7
  %t484 = icmp ne i8 %t483, 0
  br i1 %t484, label %L403, label %L404  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L403:
  ; [sparrow-logs.adb:198:19]
  ; CALL Put
  ; apply Put (procedure)
  %t488 = load i32, ptr %last_s12206
  store i32 %t488, ptr %t487  ; copy-in
  %t489 = getelementptr [2 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.490 = insertvalue {ptr, ptr} undef, ptr %t489, 0
  %fat.491 = insertvalue {ptr, ptr} %fat.data.490, ptr @.bnd25, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t487, {ptr, ptr} %fat.491)
  %t492 = load i32, ptr %t487  ; copy-out
  %t495 = icmp sge i32 %t492, 0
  %t496 = icmp sle i32 %t492, 2147483647
  %t497 = and i1 %t495, %t496
  br i1 %t497, label %L406, label %L405, !prof !1
L405:
  br label %L309  ; bound check
L406:
  store i32 %t492, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:199:19]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t501 = load i32, ptr %last_s12206
  store i32 %t501, ptr %t500  ; copy-in
  %t502 = load ptr, ptr %name__renamed_addr_s12216  ; renamed address
  %fat.503 = load {ptr, ptr}, ptr %t502
  call void @sparrow__logs__put_json_s4114229120(ptr %into_s12205, ptr %t500, {ptr, ptr} %fat.503)
  %t504 = load i32, ptr %t500  ; copy-out
  %t507 = icmp sge i32 %t504, 0
  %t508 = icmp sle i32 %t504, 2147483647
  %t509 = and i1 %t507, %t508
  br i1 %t509, label %L408, label %L407, !prof !1
L407:
  br label %L309  ; bound check
L408:
  store i32 %t504, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:200:19]
  ; CALL Put
  ; apply Put (procedure)
  %t513 = load i32, ptr %last_s12206
  store i32 %t513, ptr %t512  ; copy-in
  %t514 = getelementptr [2 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.515 = insertvalue {ptr, ptr} undef, ptr %t514, 0
  %fat.516 = insertvalue {ptr, ptr} %fat.data.515, ptr @.bnd26, 1
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t512, {ptr, ptr} %fat.516)
  %t517 = load i32, ptr %t512  ; copy-out
  %t520 = icmp sge i32 %t517, 0
  %t521 = icmp sle i32 %t517, 2147483647
  %t522 = and i1 %t520, %t521
  br i1 %t522, label %L410, label %L409, !prof !1
L409:
  br label %L309  ; bound check
L410:
  store i32 %t517, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:201:19]
  ; IF statement
  ; -- evaluate condition
  %t523 = load i8, ptr %kind_s12218
  %t524 = add i8 0, 115
  %t525 = icmp eq i8 %t523, %t524
  %t526 = zext i1 %t525 to i8
  %t527 = icmp ne i8 %t526, 0
  br i1 %t527, label %L412, label %L413  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L412:
  ; [sparrow-logs.adb:202:22]
  ; CALL Put
  ; apply Put (procedure)
  %t531 = load i32, ptr %last_s12206
  store i32 %t531, ptr %t530  ; copy-in
  %t532 = add i8 0, 34
  %t535 = zext i8 %t532 to i32
  %t536 = icmp sge i32 %t535, 0
  %t537 = icmp sle i32 %t535, 255
  %t538 = and i1 %t536, %t537
  br i1 %t538, label %L415, label %L414, !prof !1
L414:
  br label %L309  ; bound check
L415:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t530, i8 %t532)
  %t539 = load i32, ptr %t530  ; copy-out
  %t542 = icmp sge i32 %t539, 0
  %t543 = icmp sle i32 %t539, 2147483647
  %t544 = and i1 %t542, %t543
  br i1 %t544, label %L417, label %L416, !prof !1
L416:
  br label %L309  ; bound check
L417:
  store i32 %t539, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:203:22]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t548 = load i32, ptr %last_s12206
  store i32 %t548, ptr %t547  ; copy-in
  %t549 = load ptr, ptr %value__renamed_addr_s12219  ; renamed address
  %fat.550 = load {ptr, ptr}, ptr %t549
  call void @sparrow__logs__put_json_s4114229120(ptr %into_s12205, ptr %t547, {ptr, ptr} %fat.550)
  %t551 = load i32, ptr %t547  ; copy-out
  %t554 = icmp sge i32 %t551, 0
  %t555 = icmp sle i32 %t551, 2147483647
  %t556 = and i1 %t554, %t555
  br i1 %t556, label %L419, label %L418, !prof !1
L418:
  br label %L309  ; bound check
L419:
  store i32 %t551, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:204:22]
  ; CALL Put
  ; apply Put (procedure)
  %t560 = load i32, ptr %last_s12206
  store i32 %t560, ptr %t559  ; copy-in
  %t561 = add i8 0, 34
  %t564 = zext i8 %t561 to i32
  %t565 = icmp sge i32 %t564, 0
  %t566 = icmp sle i32 %t564, 255
  %t567 = and i1 %t565, %t566
  br i1 %t567, label %L421, label %L420, !prof !1
L420:
  br label %L309  ; bound check
L421:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t559, i8 %t561)
  %t568 = load i32, ptr %t559  ; copy-out
  %t571 = icmp sge i32 %t568, 0
  %t572 = icmp sle i32 %t568, 2147483647
  %t573 = and i1 %t571, %t572
  br i1 %t573, label %L423, label %L422, !prof !1
L422:
  br label %L309  ; bound check
L423:
  store i32 %t568, ptr %last_s12206  ; OUT param copy-back
  br label %L411
L413:
  ; -- ELSE branch
  ; [sparrow-logs.adb:206:22]
  ; CALL Put
  ; apply Put (procedure)
  %t577 = load i32, ptr %last_s12206
  store i32 %t577, ptr %t576  ; copy-in
  %t578 = load ptr, ptr %value__renamed_addr_s12219  ; renamed address
  %fat.579 = load {ptr, ptr}, ptr %t578
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t576, {ptr, ptr} %fat.579)
  %t580 = load i32, ptr %t576  ; copy-out
  %t583 = icmp sge i32 %t580, 0
  %t584 = icmp sle i32 %t580, 2147483647
  %t585 = and i1 %t583, %t584
  br i1 %t585, label %L425, label %L424, !prof !1
L424:
  br label %L309  ; bound check
L425:
  store i32 %t580, ptr %last_s12206  ; OUT param copy-back
  br label %L411
  ; -- END IF
L411:
  br label %L402
L404:
  ; -- ELSE branch
  ; [sparrow-logs.adb:209:19]
  ; CALL Put
  ; apply Put (procedure)
  %t589 = load i32, ptr %last_s12206
  store i32 %t589, ptr %t588  ; copy-in
  %t590 = add i8 0, 32
  %t593 = zext i8 %t590 to i32
  %t594 = icmp sge i32 %t593, 0
  %t595 = icmp sle i32 %t593, 255
  %t596 = and i1 %t594, %t595
  br i1 %t596, label %L427, label %L426, !prof !1
L426:
  br label %L309  ; bound check
L427:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t588, i8 %t590)
  %t597 = load i32, ptr %t588  ; copy-out
  %t600 = icmp sge i32 %t597, 0
  %t601 = icmp sle i32 %t597, 2147483647
  %t602 = and i1 %t600, %t601
  br i1 %t602, label %L429, label %L428, !prof !1
L428:
  br label %L309  ; bound check
L429:
  store i32 %t597, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:210:19]
  ; CALL Put_Text_Value
  ; apply Put_Text_Value (procedure)
  %t606 = load i32, ptr %last_s12206
  store i32 %t606, ptr %t605  ; copy-in
  %t607 = load ptr, ptr %name__renamed_addr_s12216  ; renamed address
  %fat.608 = load {ptr, ptr}, ptr %t607
  call void @sparrow__logs__put_text_value_s4114229120(ptr %into_s12205, ptr %t605, {ptr, ptr} %fat.608)
  %t609 = load i32, ptr %t605  ; copy-out
  %t612 = icmp sge i32 %t609, 0
  %t613 = icmp sle i32 %t609, 2147483647
  %t614 = and i1 %t612, %t613
  br i1 %t614, label %L431, label %L430, !prof !1
L430:
  br label %L309  ; bound check
L431:
  store i32 %t609, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:211:19]
  ; CALL Put
  ; apply Put (procedure)
  %t618 = load i32, ptr %last_s12206
  store i32 %t618, ptr %t617  ; copy-in
  %t619 = add i8 0, 61
  %t622 = zext i8 %t619 to i32
  %t623 = icmp sge i32 %t622, 0
  %t624 = icmp sle i32 %t622, 255
  %t625 = and i1 %t623, %t624
  br i1 %t625, label %L433, label %L432, !prof !1
L432:
  br label %L309  ; bound check
L433:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t617, i8 %t619)
  %t626 = load i32, ptr %t617  ; copy-out
  %t629 = icmp sge i32 %t626, 0
  %t630 = icmp sle i32 %t626, 2147483647
  %t631 = and i1 %t629, %t630
  br i1 %t631, label %L435, label %L434, !prof !1
L434:
  br label %L309  ; bound check
L435:
  store i32 %t626, ptr %last_s12206  ; OUT param copy-back
  ; [sparrow-logs.adb:212:19]
  ; IF statement
  ; -- evaluate condition
  %t632 = load i8, ptr %kind_s12218
  %t633 = add i8 0, 115
  %t634 = icmp eq i8 %t632, %t633
  %t635 = zext i1 %t634 to i8
  %t636 = icmp ne i8 %t635, 0
  br i1 %t636, label %L437, label %L438  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L437:
  ; [sparrow-logs.adb:213:22]
  ; CALL Put_Text_Value
  ; apply Put_Text_Value (procedure)
  %t640 = load i32, ptr %last_s12206
  store i32 %t640, ptr %t639  ; copy-in
  %t641 = load ptr, ptr %value__renamed_addr_s12219  ; renamed address
  %fat.642 = load {ptr, ptr}, ptr %t641
  call void @sparrow__logs__put_text_value_s4114229120(ptr %into_s12205, ptr %t639, {ptr, ptr} %fat.642)
  %t643 = load i32, ptr %t639  ; copy-out
  %t646 = icmp sge i32 %t643, 0
  %t647 = icmp sle i32 %t643, 2147483647
  %t648 = and i1 %t646, %t647
  br i1 %t648, label %L440, label %L439, !prof !1
L439:
  br label %L309  ; bound check
L440:
  store i32 %t643, ptr %last_s12206  ; OUT param copy-back
  br label %L436
L438:
  ; -- ELSE branch
  ; [sparrow-logs.adb:215:22]
  ; CALL Put
  ; apply Put (procedure)
  %t652 = load i32, ptr %last_s12206
  store i32 %t652, ptr %t651  ; copy-in
  %t653 = load ptr, ptr %value__renamed_addr_s12219  ; renamed address
  %fat.654 = load {ptr, ptr}, ptr %t653
  call void @sparrow__logs__put_s4114229120(ptr %into_s12205, ptr %t651, {ptr, ptr} %fat.654)
  %t655 = load i32, ptr %t651  ; copy-out
  %t658 = icmp sge i32 %t655, 0
  %t659 = icmp sle i32 %t655, 2147483647
  %t660 = and i1 %t658, %t659
  br i1 %t660, label %L442, label %L441, !prof !1
L441:
  br label %L309  ; bound check
L442:
  store i32 %t655, ptr %last_s12206  ; OUT param copy-back
  br label %L436
  ; -- END IF
L436:
  br label %L402
  ; -- END IF
L402:
  ; [sparrow-logs.adb:219:13]
  ; ASSIGN Position :=
  %t661 = load i32, ptr %value_last_s12215, !range !9
  %t662 = add i32 0, 1
  %t664 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t661, i32 %t662)
  %t665 = extractvalue {i32, i1} %t664, 0
  %t666 = extractvalue {i32, i1} %t664, 1
  br i1 %t666, label %L443, label %L444, !prof !0
L443:
  br label %L309  ; arithmetic overflow
L444:
  %t670 = icmp sge i32 %t665, 0
  %t671 = icmp sle i32 %t665, 2147483647
  %t672 = and i1 %t670, %t671
  br i1 %t672, label %L446, label %L445, !prof !1
L445:
  br label %L309  ; bound check
L446:
  store i32 %t665, ptr %position_s12213  ; assignment
  ; -- back to loop header
  br label %L343
  ; -- END LOOP (L345)
L345:
  ; [sparrow-logs.adb:222:7]
  ; IF statement
  ; -- evaluate condition
  %t673 = load i8, ptr %as_json_s12212, !range !7
  %t674 = icmp ne i8 %t673, 0
  br i1 %t674, label %L448, label %L449  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L448:
  ; [sparrow-logs.adb:223:10]
  ; CALL Put
  ; apply Put (procedure)
  %t678 = load i32, ptr %last_s12206
  store i32 %t678, ptr %t677  ; copy-in
  %t679 = add i8 0, 125
  %t682 = zext i8 %t679 to i32
  %t683 = icmp sge i32 %t682, 0
  %t684 = icmp sle i32 %t682, 255
  %t685 = and i1 %t683, %t684
  br i1 %t685, label %L451, label %L450, !prof !1
L450:
  br label %L309  ; bound check
L451:
  call void @sparrow__logs__put_s2933835437(ptr %into_s12205, ptr %t677, i8 %t679)
  %t686 = load i32, ptr %t677  ; copy-out
  %t689 = icmp sge i32 %t686, 0
  %t690 = icmp sle i32 %t686, 2147483647
  %t691 = and i1 %t689, %t690
  br i1 %t691, label %L453, label %L452, !prof !1
L452:
  br label %L309  ; bound check
L453:
  store i32 %t686, ptr %last_s12206  ; OUT param copy-back
  br label %L447
L449:
  br label %L447
  ; -- END IF
L447:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Worst_Length
  ; [sparrow-logs.adb:228:4]
; ============================================================
define i32 @sparrow__logs__worst_length_s4005523293({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %message_s12222 = alloca {ptr, ptr}
  %details_s12223 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %message_s12222
  store {ptr, ptr} %p1, ptr %details_s12223
  ; [sparrow-logs.adb:229:31]
  ; RETURN from Worst_Length
  %t5 = add i32 0, 96
  %t6 = add i32 0, 6
  %t8 = load {ptr, ptr}, ptr %message_s12222
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t21 = sext i32 %t6 to i64
  %t22 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t21, i64 %t19)
  %t23 = extractvalue {i64, i1} %t22, 0
  %t24 = extractvalue {i64, i1} %t22, 1
  br i1 %t24, label %L456, label %L457, !prof !0
L456:
  br label %L458
L458:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L457:
  %t27 = sext i32 %t5 to i64
  %t28 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t27, i64 %t23)
  %t29 = extractvalue {i64, i1} %t28, 0
  %t30 = extractvalue {i64, i1} %t28, 1
  br i1 %t30, label %L459, label %L460, !prof !0
L459:
  br label %L458  ; arithmetic overflow
L460:
  %t31 = add i32 0, 8
  %t33 = load {ptr, ptr}, ptr %details_s12223
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = sext i32 %a1.first.36 to i64
  %t40 = sext i32 %a1.last.38 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t46 = sext i32 %t31 to i64
  %t47 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t46, i64 %t44)
  %t48 = extractvalue {i64, i1} %t47, 0
  %t49 = extractvalue {i64, i1} %t47, 1
  br i1 %t49, label %L461, label %L462, !prof !0
L461:
  br label %L458  ; arithmetic overflow
L462:
  %t51 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t29, i64 %t48)
  %t52 = extractvalue {i64, i1} %t51, 0
  %t53 = extractvalue {i64, i1} %t51, 1
  br i1 %t53, label %L463, label %L464, !prof !0
L463:
  br label %L458  ; arithmetic overflow
L464:
  %t54 = trunc i64 %t52 to i32
  %t57 = icmp sge i32 %t54, 1
  %t58 = icmp sle i32 %t54, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L466, label %L465, !prof !1
L465:
  br label %L458  ; bound check
L466:
  ret i32 %t54
}


; ============================================================
; FUNCTION Format_Line
  ; [sparrow-logs.adb:231:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__format_line_s4274324660(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %at_level_s12224 = alloca i8
  %message_s12225 = alloca {ptr, ptr}
  %details_s12226 = alloca {ptr, ptr}
  %t6 = alloca ptr
  %room_s12232 = alloca i32
  %line_s12233 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12234 = alloca i32
  %t53 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.90 = alloca [2 x i32]  ; bounds for 1 dims
  %line_s12235 = alloca {ptr, ptr}
  %last_s12236 = alloca i32
  %t153 = alloca {ptr, ptr}  ; by-ref fat ptr for dereferenced actual
  %t155 = alloca i32  ; copy-in/copy-out temp
  %result_s12237 = alloca {ptr, ptr}
  %a.bounds.slot.196 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.219 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L468, label %L467, !prof !1  ; stack extent probe
L467:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L468
L468:
  ; Frame for nested function access
  store i8 %p0, ptr %at_level_s12224
  store {ptr, ptr} %p1, ptr %message_s12225
  store {ptr, ptr} %p2, ptr %details_s12226
  call void @__ada_pool_open (ptr @__ada_pool.text_access_s12227)  ; the master of this collection is entered
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L469
L471:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L470
L469:
  ; [sparrow-logs.adb:234:7]
  ; CONST Room : i32
  ; apply Worst_Length (function)
  %t8 = load {ptr, ptr}, ptr %message_s12225
  %t9 = load {ptr, ptr}, ptr %details_s12226
  %t10 = invoke i32 @sparrow__logs__worst_length_s4005523293({ptr, ptr} %t8, {ptr, ptr} %t9)
          to label %L473 unwind label %L472
L473:
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t10, ptr %room_s12232
  ; [sparrow-logs.adb:236:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i32, ptr %room_s12232, !range !10
  %t12 = add i32 0, 16384
  %t13 = icmp sle i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L475, label %L476  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L475:
  ; [sparrow-logs.adb:237:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-logs.adb:238:13]
  ; VAR Line : {ptr, ptr}
  %t16 = load i32, ptr %room_s12232, !range !10
  %t20 = icmp slt i32 1, 1
  %t21 = icmp sgt i32 %t16, 2147483647
  %t22 = or i1 %t20, %t21
  %t23 = icmp sle i32 1, %t16
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L477, label %L478, !prof !0
L477:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; index range not compatible with index subtype
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L478:
  %t29 = sext i32 1 to i64
  %t30 = sext i32 %t16 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = mul i64 %t34, 1
  %t36 = icmp ugt i64 %t35, 2147483647
  br i1 %t36, label %L479, label %L480, !prof !0
L479:
  %t37 = ptrtoint ptr @__exc.storage_error to i64
  %t38 = inttoptr i64 %t37 to ptr
  store ptr %t38, ptr @__current_exception  ; array object size exceeds INTEGER range
  %t39 = load ptr, ptr @__pending_detail
  store ptr %t39, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L480:
  %stack.now.40 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.41 = ptrtoint ptr %stack.now.40 to i64
  %frame.reaches = sub i64 %stack.now.addr.41, %t35  ; where this frame reaches
  %stack.floor.43 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.44 = icmp ugt i64 %frame.reaches, %stack.floor.43
  br i1 %stack.fits.44, label %L482, label %L481, !prof !1  ; stack extent probe
L481:
  invoke void @__ada_stack_check(i64 %t35)  ; storage exhaustion check
          to label %L483 unwind label %L472
L483:
  br label %L482
L482:
  %t45 = alloca i8, i64 %t35, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t45)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t16, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %line_s12233
  ; [sparrow-logs.adb:239:13]
  ; VAR Last : i32
  ; [sparrow-logs.adb:241:13]
  ; CALL Format_Into
  ; apply Format_Into (procedure)
  %t54 = load i32, ptr %last_s12234
  store i32 %t54, ptr %t53  ; copy-in
  %t55 = load i8, ptr %at_level_s12224, !range !8
  %t56 = load {ptr, ptr}, ptr %message_s12225
  %t57 = load {ptr, ptr}, ptr %details_s12226
  invoke void @sparrow__logs__format_into_s4290586569(ptr %line_s12233, ptr %t53, i8 %t55, {ptr, ptr} %t56, {ptr, ptr} %t57)
          to label %L484 unwind label %L472
L484:
  %t58 = load i32, ptr %t53  ; copy-out
  %t61 = icmp sge i32 %t58, 0
  %t62 = icmp sle i32 %t58, 2147483647
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L486, label %L485, !prof !1
L485:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  %t65 = inttoptr i64 %t64 to ptr
  store ptr %t65, ptr @__current_exception  ; bound check
  %t66 = load ptr, ptr @__pending_detail
  store ptr %t66, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L486:
  store i32 %t58, ptr %last_s12234  ; OUT param copy-back
  ; [sparrow-logs.adb:242:13]
  ; RETURN from Format_Line
  ; apply Line (symbol)
  %t67 = load {ptr, ptr}, ptr %line_s12233
  %a.data = extractvalue {ptr, ptr} %t67, 0
  %a.bounds = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.72
  %t74 = add i32 0, 1
  %t75 = load i32, ptr %last_s12234
  %t76 = icmp slt i32 %t74, %a1.first
  %t77 = icmp sgt i32 %t74, %a1.last
  %t78 = or i1 %t76, %t77
  %t79 = icmp slt i32 %t75, %a1.first
  %t80 = or i1 %t78, %t79
  %t81 = icmp sgt i32 %t75, %a1.last
  %t82 = or i1 %t80, %t81
  %t83 = icmp sle i32 %t74, %t75
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L487, label %L488, !prof !0
L487:
  %t85 = ptrtoint ptr @__exc.constraint_error to i64
  %t86 = inttoptr i64 %t85 to ptr
  store ptr %t86, ptr @__current_exception  ; slice bound outside array
  %t87 = load ptr, ptr @__pending_detail
  store ptr %t87, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L488:
  %t88 = sub i32 %t74, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t88  ; &A (slice'FIRST)
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot.90, i32 0
  store i32 %t74, ptr %a1.first.addr.91
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.slot.90, i32 1
  store i32 %t75, ptr %a1.last.addr.92
  %fat.data.93 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.94 = insertvalue {ptr, ptr} %fat.data.93, ptr %a.bounds.slot.90, 1
  %a.data.95 = extractvalue {ptr, ptr} %fat.94, 0
  %a.bounds.96 = extractvalue {ptr, ptr} %fat.94, 1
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
  %t107 = mul i64 %t106, 1
  %a.block.bytes = add i64 %t107, 8  ; bounds and elements together
  %a.bounds.109 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L489 unwind label %L472
L489:
  %a.data.110 = getelementptr i8, ptr %a.bounds.109, i64 8
  %a.bounds.111 = extractvalue {ptr, ptr} %fat.94, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.109, ptr %a.bounds.111, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.110, ptr %a.data.95, i64 %t107, i1 false)
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %a.data.110, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr %a.bounds.109, 1
  call void @__ada_pool_close (ptr @__ada_pool.text_access_s12227)  ; the master of this collection is left
  ret {ptr, ptr} %fat.113
L476:
  ; -- ELSE branch
  ; [sparrow-logs.adb:245:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-logs.adb:246:13]
  ; VAR Line : {ptr, ptr}
  %t115 = load i32, ptr %room_s12232, !range !10
  %t116 = icmp sgt i32 1, %t115
  br i1 %t116, label %L490, label %L491
L491:
  %t119 = icmp sge i32 1, 1
  %t120 = icmp sle i32 1, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L493, label %L492, !prof !1
L492:
  %t122 = ptrtoint ptr @__exc.constraint_error to i64
  %t123 = inttoptr i64 %t122 to ptr
  store ptr %t123, ptr @__current_exception  ; bound check
  %t124 = load ptr, ptr @__pending_detail
  store ptr %t124, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L493:
  %t127 = icmp sge i32 %t115, 1
  %t128 = icmp sle i32 %t115, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L495, label %L494, !prof !1
L494:
  %t130 = ptrtoint ptr @__exc.constraint_error to i64
  %t131 = inttoptr i64 %t130 to ptr
  store ptr %t131, ptr @__current_exception  ; bound check
  %t132 = load ptr, ptr @__pending_detail
  store ptr %t132, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L495:
  br label %L490
L490:
  %t133 = sext i32 1 to i64
  %t134 = sext i32 %t115 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = add i64 %t138, 8  ; the bounds lead the elements
  %t140 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.text_access_s12227, i64 %t139)  ; collection pool
          to label %L496 unwind label %L472
L496:
  %t141 = getelementptr i8, ptr %t140, i64 8  ; past the bounds
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %t140, i32 0
  store i32 1, ptr %a1.first.addr.142
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %t140, i32 1
  store i32 %t115, ptr %a1.last.addr.143
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t141, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr %t140, 1
  store {ptr, ptr} %fat.145, ptr %line_s12235
  ; [sparrow-logs.adb:247:13]
  ; VAR Last : i32
  ; [sparrow-logs.adb:249:13]
  ; CALL Format_Into
  ; apply Format_Into (procedure)
  %t146 = load {ptr, ptr}, ptr %line_s12235
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %t148 = icmp eq ptr %a.data.147, null
  br i1 %t148, label %L497, label %L498, !prof !0
L497:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  %t150 = inttoptr i64 %t149 to ptr
  store ptr %t150, ptr @__current_exception  ; access check (null dereference)
  %t151 = load ptr, ptr @__pending_detail
  store ptr %t151, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L498:
  %a.data.152 = extractvalue {ptr, ptr} %t146, 0
  store {ptr, ptr} %t146, ptr %t153
  %t156 = load i32, ptr %last_s12236
  store i32 %t156, ptr %t155  ; copy-in
  %t157 = load i8, ptr %at_level_s12224, !range !8
  %t158 = load {ptr, ptr}, ptr %message_s12225
  %t159 = load {ptr, ptr}, ptr %details_s12226
  invoke void @sparrow__logs__format_into_s4290586569(ptr %t153, ptr %t155, i8 %t157, {ptr, ptr} %t158, {ptr, ptr} %t159)
          to label %L499 unwind label %L472
L499:
  %t160 = load i32, ptr %t155  ; copy-out
  %t163 = icmp sge i32 %t160, 0
  %t164 = icmp sle i32 %t160, 2147483647
  %t165 = and i1 %t163, %t164
  br i1 %t165, label %L501, label %L500, !prof !1
L500:
  %t166 = ptrtoint ptr @__exc.constraint_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; bound check
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L501:
  store i32 %t160, ptr %last_s12236  ; OUT param copy-back
  ; [sparrow-logs.adb:250:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-logs.adb:250:20]
  ; CONST Result : {ptr, ptr}
  ; apply Line (symbol)
  %t169 = load {ptr, ptr}, ptr %line_s12235
  %a.data.170 = extractvalue {ptr, ptr} %t169, 0
  %a.bounds.171 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  %a1.first.173 = load i32, ptr %a1.first.addr.172
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %t176 = icmp eq ptr %a.data.170, null
  br i1 %t176, label %L502, label %L503, !prof !0
L502:
  %t177 = ptrtoint ptr @__exc.constraint_error to i64
  %t178 = inttoptr i64 %t177 to ptr
  store ptr %t178, ptr @__current_exception  ; access check (null dereference)
  %t179 = load ptr, ptr @__pending_detail
  store ptr %t179, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L503:
  %t180 = add i32 0, 1
  %t181 = load i32, ptr %last_s12236
  %t182 = icmp slt i32 %t180, %a1.first.173
  %t183 = icmp sgt i32 %t180, %a1.last.175
  %t184 = or i1 %t182, %t183
  %t185 = icmp slt i32 %t181, %a1.first.173
  %t186 = or i1 %t184, %t185
  %t187 = icmp sgt i32 %t181, %a1.last.175
  %t188 = or i1 %t186, %t187
  %t189 = icmp sle i32 %t180, %t181
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L504, label %L505, !prof !0
L504:
  %t191 = ptrtoint ptr @__exc.constraint_error to i64
  %t192 = inttoptr i64 %t191 to ptr
  store ptr %t192, ptr @__current_exception  ; slice bound outside array
  %t193 = load ptr, ptr @__pending_detail
  store ptr %t193, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L471
L505:
  %t194 = sub i32 %t180, %a1.first.173
  %slice.data.195 = getelementptr inbounds [1 x i8], ptr %a.data.170, i32 %t194  ; &A (slice'FIRST)
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.slot.196, i32 0
  store i32 %t180, ptr %a1.first.addr.197
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.slot.196, i32 1
  store i32 %t181, ptr %a1.last.addr.198
  %fat.data.199 = insertvalue {ptr, ptr} undef, ptr %slice.data.195, 0
  %fat.200 = insertvalue {ptr, ptr} %fat.data.199, ptr %a.bounds.slot.196, 1
  %a.data.201 = extractvalue {ptr, ptr} %fat.200, 0
  %a.bounds.202 = extractvalue {ptr, ptr} %fat.200, 1
  %a1.first.addr.203 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  %a1.first.204 = load i32, ptr %a1.first.addr.203
  %a1.last.addr.205 = getelementptr inbounds i32, ptr %a.bounds.202, i32 1
  %a1.last.206 = load i32, ptr %a1.last.addr.205
  %t207 = sext i32 %a1.first.204 to i64
  %t208 = sext i32 %a1.last.206 to i64
  %t209 = sub i64 %t208, %t207
  %t210 = add i64 %t209, 1
  %t211 = icmp sgt i64 %t207, %t208
  %t212 = select i1 %t211, i64 0, i64 %t210
  %stack.now.213 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.214 = ptrtoint ptr %stack.now.213 to i64
  %frame.reaches.215 = sub i64 %stack.now.addr.214, %t212  ; where this frame reaches
  %stack.floor.216 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.217 = icmp ugt i64 %frame.reaches.215, %stack.floor.216
  br i1 %stack.fits.217, label %L507, label %L506, !prof !1  ; stack extent probe
L506:
  invoke void @__ada_stack_check(i64 %t212)  ; storage exhaustion check
          to label %L508 unwind label %L472
L508:
  br label %L507
L507:
  %t218 = alloca i8, i64 %t212, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t218)
  call void @llvm.memcpy.p0.p0.i64(ptr %t218, ptr %a.data.201, i64 %t212, i1 false)
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 0
  store i32 %a1.first.204, ptr %a1.first.addr.220
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 1
  store i32 %a1.last.206, ptr %a1.last.addr.221
  %fat.data.222 = insertvalue {ptr, ptr} undef, ptr %t218, 0
  %fat.223 = insertvalue {ptr, ptr} %fat.data.222, ptr %a.bounds.slot.219, 1
  store {ptr, ptr} %fat.223, ptr %result_s12237
  ; [sparrow-logs.adb:251:16]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.225 = load {ptr, ptr}, ptr %line_s12235
  %a.data.226 = extractvalue {ptr, ptr} %fat.225, 0
  %t227 = icmp eq ptr %a.data.226, null
  br i1 %t227, label %L509, label %L510
L510:
  %a.bounds.228 = extractvalue {ptr, ptr} %fat.225, 1
  %a1.first.addr.229 = getelementptr inbounds i32, ptr %a.bounds.228, i32 0
  %a1.first.230 = load i32, ptr %a1.first.addr.229
  %a1.last.addr.231 = getelementptr inbounds i32, ptr %a.bounds.228, i32 1
  %a1.last.232 = load i32, ptr %a1.last.addr.231
  %t233 = sext i32 %a1.first.230 to i64
  %t234 = sext i32 %a1.last.232 to i64
  %t235 = sub i64 %t234, %t233
  %t236 = add i64 %t235, 1
  %t237 = icmp sgt i64 %t233, %t234
  %t238 = select i1 %t237, i64 0, i64 %t236
  %t239 = icmp slt i64 %t238, 0
  %t240 = select i1 %t239, i64 0, i64 %t238
  %t241 = add i64 %t240, 8  ; and the bounds before them
  invoke void @__ada_pool_free (ptr @__ada_pool.text_access_s12227, ptr %a.bounds.228, i64 %t241)
          to label %L511 unwind label %L472
L511:
  br label %L509
L509:
  store {ptr, ptr} zeroinitializer, ptr %line_s12235
  ; [sparrow-logs.adb:250:13]
  ; RETURN from Format_Line
  %t242 = load {ptr, ptr}, ptr %result_s12237
  %a.data.243 = extractvalue {ptr, ptr} %t242, 0
  %a.bounds.244 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %t249 = sext i32 %a1.first.246 to i64
  %t250 = sext i32 %a1.last.248 to i64
  %t251 = sub i64 %t250, %t249
  %t252 = add i64 %t251, 1
  %t253 = icmp sgt i64 %t249, %t250
  %t254 = select i1 %t253, i64 0, i64 %t252
  %t255 = mul i64 %t254, 1
  %a.block.bytes.256 = add i64 %t255, 8  ; bounds and elements together
  %a.bounds.257 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.256)
          to label %L512 unwind label %L472
L512:
  %a.data.258 = getelementptr i8, ptr %a.bounds.257, i64 8
  %a.bounds.259 = extractvalue {ptr, ptr} %t242, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.257, ptr %a.bounds.259, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.258, ptr %a.data.243, i64 %t255, i1 false)
  %fat.data.260 = insertvalue {ptr, ptr} undef, ptr %a.data.258, 0
  %fat.261 = insertvalue {ptr, ptr} %fat.data.260, ptr %a.bounds.257, 1
  call void @__ada_pool_close (ptr @__ada_pool.text_access_s12227)  ; the master of this collection is left
  ret {ptr, ptr} %fat.261
  ; -- END IF
L474:
  br label %L513
L472:
  %t262 = landingpad { ptr, i32 }
          cleanup
  br label %L471
L470:
  call void @__ada_pool_close (ptr @__ada_pool.text_access_s12227)  ; the master of this collection is left
  call void @__ada_reraise()
  unreachable
L513:
  call void @__ada_pool_close (ptr @__ada_pool.text_access_s12227)  ; the master of this collection is left
  br label %L514
L514:
  %t263 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t263)  ; missing return
  unreachable
}

  ; [sparrow-logs.adb:260:4]
  ; CONST Line_Close : i32

; ============================================================
; PROCEDURE Start
  ; [sparrow-logs.adb:262:4]
; ============================================================
define void @sparrow__logs__start_s4179053747(ptr nonnull noalias nocapture %p0, i8 %p1, {ptr, ptr} %p2) {
entry:
  %at_level_s12240 = alloca i8
  %message_s12241 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t241 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t261 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.276 = alloca [2 x i32]  ; bounds for 1 dims
  %t284 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t304 = alloca i32  ; copy-in/copy-out temp
  %t307 = alloca i192, align 8  ; the result came back as a value
  %a.bounds.slot.320 = alloca [2 x i32]  ; bounds for 1 dims
  %t328 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t348 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.363 = alloca [2 x i32]  ; bounds for 1 dims
  %t371 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t391 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.405 = alloca [2 x i32]  ; bounds for 1 dims
  %t413 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t433 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.448 = alloca [2 x i32]  ; bounds for 1 dims
  %t456 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t476 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.489 = alloca [2 x i32]  ; bounds for 1 dims
  %t497 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t517 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.536 = alloca [2 x i32]  ; bounds for 1 dims
  %t544 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t564 = alloca i32  ; copy-in/copy-out temp
  %t567 = alloca i192, align 8  ; the result came back as a value
  %a.bounds.slot.580 = alloca [2 x i32]  ; bounds for 1 dims
  %t588 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t608 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.627 = alloca [2 x i32]  ; bounds for 1 dims
  %t635 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t655 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.674 = alloca [2 x i32]  ; bounds for 1 dims
  %t682 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t702 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L516, label %L515, !prof !1  ; stack extent probe
L515:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L516
L516:
  %this_s12239 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %at_level_s12240
  store {ptr, ptr} %p2, ptr %message_s12241
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:263:7]
  ; ASSIGN .Last :=
  %t8 = getelementptr i8, ptr %this_s12239, i64 0
  %t9 = load i32, ptr %t8  ; instance discriminant
  %t10 = sext i32 %t9 to i64
  %t13 = add i64 0, 4
  %t16 = sext i64 1 to i128
  %t17 = sext i64 %t10 to i128
  %t18 = sub i128 %t17, %t16
  %t19 = add i128 %t18, 1
  %t20 = icmp sgt i128 %t16, %t17
  %t21 = select i1 %t20, i128 0, i128 %t19
  %t22 = trunc i128 %t21 to i64
  %t23 = mul i64 1, %t22
  %t24 = add i64 %t13, %t23
  %t25 = getelementptr i8, ptr %this_s12239, i64 %t24  ; placed field
  %t26 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t26, ptr %t25  ; assignment
  ; [sparrow-logs.adb:264:7]
  ; ASSIGN .At_Level :=
  %t28 = getelementptr i8, ptr %this_s12239, i64 0
  %t29 = load i32, ptr %t28  ; instance discriminant
  %t30 = sext i32 %t29 to i64
  %t33 = add i64 0, 4
  %t36 = sext i64 1 to i128
  %t37 = sext i64 %t30 to i128
  %t38 = sub i128 %t37, %t36
  %t39 = add i128 %t38, 1
  %t40 = icmp sgt i128 %t36, %t37
  %t41 = select i1 %t40, i128 0, i128 %t39
  %t42 = trunc i128 %t41 to i64
  %t43 = mul i64 1, %t42
  %t44 = add i64 %t33, %t43
  %t46 = add i64 %t44, 4
  %t47 = getelementptr i8, ptr %this_s12239, i64 %t46  ; placed field
  %t48 = load i8, ptr %at_level_s12240, !range !8
  ; bound check omitted: the operands confine the value to Level
  store i8 %t48, ptr %t47  ; assignment
  ; [sparrow-logs.adb:265:7]
  ; ASSIGN .Truncated :=
  %t50 = getelementptr i8, ptr %this_s12239, i64 0
  %t51 = load i32, ptr %t50  ; instance discriminant
  %t52 = sext i32 %t51 to i64
  %t55 = add i64 0, 4
  %t58 = sext i64 1 to i128
  %t59 = sext i64 %t52 to i128
  %t60 = sub i128 %t59, %t58
  %t61 = add i128 %t60, 1
  %t62 = icmp sgt i128 %t58, %t59
  %t63 = select i1 %t62, i128 0, i128 %t61
  %t64 = trunc i128 %t63 to i64
  %t65 = mul i64 1, %t64
  %t66 = add i64 %t55, %t65
  %t68 = add i64 %t66, 4
  %t70 = add i64 %t68, 1
  %t72 = add i64 %t70, 1
  %t74 = add i64 %t72, 1
  %t75 = getelementptr i8, ptr %this_s12239, i64 %t74  ; placed field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t75  ; assignment
  ; [sparrow-logs.adb:266:7]
  ; ASSIGN .As_Json :=
  %t78 = getelementptr i8, ptr %this_s12239, i64 0
  %t79 = load i32, ptr %t78  ; instance discriminant
  %t80 = sext i32 %t79 to i64
  %t83 = add i64 0, 4
  %t86 = sext i64 1 to i128
  %t87 = sext i64 %t80 to i128
  %t88 = sub i128 %t87, %t86
  %t89 = add i128 %t88, 1
  %t90 = icmp sgt i128 %t86, %t87
  %t91 = select i1 %t90, i128 0, i128 %t89
  %t92 = trunc i128 %t91 to i64
  %t93 = mul i64 1, %t92
  %t94 = add i64 %t83, %t93
  %t96 = add i64 %t94, 4
  %t98 = add i64 %t96, 1
  %t100 = add i64 %t98, 1
  %t101 = getelementptr i8, ptr %this_s12239, i64 %t100  ; placed field
  %t102 = load atomic volatile i8, ptr @sparrow__logs__style_now seq_cst, align 1
  %t104 = icmp eq i8 %t102, 1
  %t105 = zext i1 %t104 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t105, ptr %t101  ; assignment
  ; [sparrow-logs.adb:267:7]
  ; ASSIGN .Active :=
  %t107 = getelementptr i8, ptr %this_s12239, i64 0
  %t108 = load i32, ptr %t107  ; instance discriminant
  %t109 = sext i32 %t108 to i64
  %t112 = add i64 0, 4
  %t115 = sext i64 1 to i128
  %t116 = sext i64 %t109 to i128
  %t117 = sub i128 %t116, %t115
  %t118 = add i128 %t117, 1
  %t119 = icmp sgt i128 %t115, %t116
  %t120 = select i1 %t119, i128 0, i128 %t118
  %t121 = trunc i128 %t120 to i64
  %t122 = mul i64 1, %t121
  %t123 = add i64 %t112, %t122
  %t125 = add i64 %t123, 4
  %t127 = add i64 %t125, 1
  %t128 = getelementptr i8, ptr %this_s12239, i64 %t127  ; placed field
  ; apply Enabled (function)
  %t129 = load i8, ptr %at_level_s12240, !range !8
  %t130 = call i8 @sparrow__logs__enabled_s2965963150(i8 %t129)
  %t131 = icmp ne i8 %t130, 0
  br label %Landthen_check519
Landthen_check519:
  br i1 %t131, label %Landthen_right517, label %Landthen_done518
Landthen_right517:
  %t132 = add i32 0, 64
  %t133 = add i32 0, 6
  %t135 = load {ptr, ptr}, ptr %message_s12241
  %a.bounds = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t141 = sext i32 %a1.first to i64
  %t142 = sext i32 %a1.last to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t148 = sext i32 %t133 to i64
  %t149 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t148, i64 %t146)
  %t150 = extractvalue {i64, i1} %t149, 0
  %t151 = extractvalue {i64, i1} %t149, 1
  br i1 %t151, label %L520, label %L521, !prof !0
L520:
  br label %L522
L522:
  %t152 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t152)  ; arithmetic overflow
  unreachable
L521:
  %t154 = sext i32 %t132 to i64
  %t155 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t154, i64 %t150)
  %t156 = extractvalue {i64, i1} %t155, 0
  %t157 = extractvalue {i64, i1} %t155, 1
  br i1 %t157, label %L523, label %L524, !prof !0
L523:
  br label %L522  ; arithmetic overflow
L524:
  %t160 = sext i32 32 to i64
  %t161 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t156, i64 %t160)
  %t162 = extractvalue {i64, i1} %t161, 0
  %t163 = extractvalue {i64, i1} %t161, 1
  br i1 %t163, label %L525, label %L526, !prof !0
L525:
  br label %L522  ; arithmetic overflow
L526:
  %t165 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t166 = load i32, ptr %t165  ; .Capacity
  %t168 = sext i32 %t166 to i64
  %t167 = icmp sle i64 %t162, %t168
  %t169 = zext i1 %t167 to i8
  %t170 = icmp ne i8 %t169, 0
  br label %Landthen_merge527
Landthen_merge527:
  br label %Landthen_done518
Landthen_done518:
  %t171 = phi i1 [ false, %Landthen_check519 ], [ %t170, %Landthen_merge527 ]
  %t172 = zext i1 %t171 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t172, ptr %t128  ; assignment
  ; [sparrow-logs.adb:268:7]
  ; IF statement
  ; -- evaluate condition
  %t174 = getelementptr i8, ptr %this_s12239, i64 0
  %t175 = load i32, ptr %t174  ; instance discriminant
  %t176 = sext i32 %t175 to i64
  %t179 = add i64 0, 4
  %t182 = sext i64 1 to i128
  %t183 = sext i64 %t176 to i128
  %t184 = sub i128 %t183, %t182
  %t185 = add i128 %t184, 1
  %t186 = icmp sgt i128 %t182, %t183
  %t187 = select i1 %t186, i128 0, i128 %t185
  %t188 = trunc i128 %t187 to i64
  %t189 = mul i64 1, %t188
  %t190 = add i64 %t179, %t189
  %t192 = add i64 %t190, 4
  %t194 = add i64 %t192, 1
  %t195 = getelementptr i8, ptr %this_s12239, i64 %t194  ; placed field
  %t196 = load i8, ptr %t195  ; .Active
  %t198 = icmp ne i8 %t196, 0
  %t199 = xor i1 %t198, 1
  %t197 = zext i1 %t199 to i8
  %t200 = icmp ne i8 %t197, 0
  br i1 %t200, label %L529, label %L530  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L529:
  ; [sparrow-logs.adb:269:10]
  ; RETURN from Start
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L530:
  br label %L528
  ; -- END IF
L528:
  ; [sparrow-logs.adb:271:7]
  ; IF statement
  ; -- evaluate condition
  %t203 = getelementptr i8, ptr %this_s12239, i64 0
  %t204 = load i32, ptr %t203  ; instance discriminant
  %t205 = sext i32 %t204 to i64
  %t208 = add i64 0, 4
  %t211 = sext i64 1 to i128
  %t212 = sext i64 %t205 to i128
  %t213 = sub i128 %t212, %t211
  %t214 = add i128 %t213, 1
  %t215 = icmp sgt i128 %t211, %t212
  %t216 = select i1 %t215, i128 0, i128 %t214
  %t217 = trunc i128 %t216 to i64
  %t218 = mul i64 1, %t217
  %t219 = add i64 %t208, %t218
  %t221 = add i64 %t219, 4
  %t223 = add i64 %t221, 1
  %t225 = add i64 %t223, 1
  %t226 = getelementptr i8, ptr %this_s12239, i64 %t225  ; placed field
  %t227 = load i8, ptr %t226  ; .As_Json
  %t228 = icmp ne i8 %t227, 0
  br i1 %t228, label %L532, label %L533  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L532:
  ; [sparrow-logs.adb:272:10]
  ; CALL Put
  ; apply Put (procedure)
  %t230 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t232 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t235 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t236 = load i32, ptr %t235  ; .Capacity
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.237
  %a1.last.addr.238 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t236, ptr %a1.last.addr.238
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t232, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t241
  %t243 = getelementptr i8, ptr %this_s12239, i64 0
  %t244 = load i32, ptr %t243  ; instance discriminant
  %t245 = sext i32 %t244 to i64
  %t248 = add i64 0, 4
  %t251 = sext i64 1 to i128
  %t252 = sext i64 %t245 to i128
  %t253 = sub i128 %t252, %t251
  %t254 = add i128 %t253, 1
  %t255 = icmp sgt i128 %t251, %t252
  %t256 = select i1 %t255, i128 0, i128 %t254
  %t257 = trunc i128 %t256 to i64
  %t258 = mul i64 1, %t257
  %t259 = add i64 %t248, %t258
  %t260 = getelementptr i8, ptr %this_s12239, i64 %t259  ; placed field
  %t262 = load i32, ptr %t260
  store i32 %t262, ptr %t261  ; copy-in
  %t263 = getelementptr [9 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %t263, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd27, 1
  call void @sparrow__logs__put_s4114229120(ptr %t241, ptr %t261, {ptr, ptr} %fat.265)
  %t266 = load i32, ptr %t261  ; copy-out
  %t269 = icmp sge i32 %t266, 0
  %t270 = icmp sle i32 %t266, 2147483647
  %t271 = and i1 %t269, %t270
  br i1 %t271, label %L535, label %L534, !prof !1
L534:
  br label %L522  ; bound check
L535:
  store i32 %t266, ptr %t260  ; OUT param copy-back
  ; [sparrow-logs.adb:273:10]
  ; CALL Put
  ; apply Put (procedure)
  %t273 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t275 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t278 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t279 = load i32, ptr %t278  ; .Capacity
  %a1.first.addr.280 = getelementptr inbounds i32, ptr %a.bounds.slot.276, i32 0
  store i32 1, ptr %a1.first.addr.280
  %a1.last.addr.281 = getelementptr inbounds i32, ptr %a.bounds.slot.276, i32 1
  store i32 %t279, ptr %a1.last.addr.281
  %fat.data.282 = insertvalue {ptr, ptr} undef, ptr %t275, 0
  %fat.283 = insertvalue {ptr, ptr} %fat.data.282, ptr %a.bounds.slot.276, 1
  store {ptr, ptr} %fat.283, ptr %t284
  %t286 = getelementptr i8, ptr %this_s12239, i64 0
  %t287 = load i32, ptr %t286  ; instance discriminant
  %t288 = sext i32 %t287 to i64
  %t291 = add i64 0, 4
  %t294 = sext i64 1 to i128
  %t295 = sext i64 %t288 to i128
  %t296 = sub i128 %t295, %t294
  %t297 = add i128 %t296, 1
  %t298 = icmp sgt i128 %t294, %t295
  %t299 = select i1 %t298, i128 0, i128 %t297
  %t300 = trunc i128 %t299 to i64
  %t301 = mul i64 1, %t300
  %t302 = add i64 %t291, %t301
  %t303 = getelementptr i8, ptr %this_s12239, i64 %t302  ; placed field
  %t305 = load i32, ptr %t303
  store i32 %t305, ptr %t304  ; copy-in
  %t306 = call i192 @sparrow__logs__timestamp_s3376723893()
  store i192 %t306, ptr %t307, align 8
  %fat.data.308 = insertvalue {ptr, ptr} undef, ptr %t307, 0
  %fat.309 = insertvalue {ptr, ptr} %fat.data.308, ptr @.bnd28, 1
  call void @sparrow__logs__put_s4114229120(ptr %t284, ptr %t304, {ptr, ptr} %fat.309)
  %t310 = load i32, ptr %t304  ; copy-out
  %t313 = icmp sge i32 %t310, 0
  %t314 = icmp sle i32 %t310, 2147483647
  %t315 = and i1 %t313, %t314
  br i1 %t315, label %L537, label %L536, !prof !1
L536:
  br label %L522  ; bound check
L537:
  store i32 %t310, ptr %t303  ; OUT param copy-back
  ; [sparrow-logs.adb:274:10]
  ; CALL Put
  ; apply Put (procedure)
  %t317 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t319 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t322 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t323 = load i32, ptr %t322  ; .Capacity
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.slot.320, i32 0
  store i32 1, ptr %a1.first.addr.324
  %a1.last.addr.325 = getelementptr inbounds i32, ptr %a.bounds.slot.320, i32 1
  store i32 %t323, ptr %a1.last.addr.325
  %fat.data.326 = insertvalue {ptr, ptr} undef, ptr %t319, 0
  %fat.327 = insertvalue {ptr, ptr} %fat.data.326, ptr %a.bounds.slot.320, 1
  store {ptr, ptr} %fat.327, ptr %t328
  %t330 = getelementptr i8, ptr %this_s12239, i64 0
  %t331 = load i32, ptr %t330  ; instance discriminant
  %t332 = sext i32 %t331 to i64
  %t335 = add i64 0, 4
  %t338 = sext i64 1 to i128
  %t339 = sext i64 %t332 to i128
  %t340 = sub i128 %t339, %t338
  %t341 = add i128 %t340, 1
  %t342 = icmp sgt i128 %t338, %t339
  %t343 = select i1 %t342, i128 0, i128 %t341
  %t344 = trunc i128 %t343 to i64
  %t345 = mul i64 1, %t344
  %t346 = add i64 %t335, %t345
  %t347 = getelementptr i8, ptr %this_s12239, i64 %t346  ; placed field
  %t349 = load i32, ptr %t347
  store i32 %t349, ptr %t348  ; copy-in
  %t350 = getelementptr [11 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %t350, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr @.bnd29, 1
  call void @sparrow__logs__put_s4114229120(ptr %t328, ptr %t348, {ptr, ptr} %fat.352)
  %t353 = load i32, ptr %t348  ; copy-out
  %t356 = icmp sge i32 %t353, 0
  %t357 = icmp sle i32 %t353, 2147483647
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L539, label %L538, !prof !1
L538:
  br label %L522  ; bound check
L539:
  store i32 %t353, ptr %t347  ; OUT param copy-back
  ; [sparrow-logs.adb:275:10]
  ; CALL Put
  ; apply Put (procedure)
  %t360 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t362 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t365 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t366 = load i32, ptr %t365  ; .Capacity
  %a1.first.addr.367 = getelementptr inbounds i32, ptr %a.bounds.slot.363, i32 0
  store i32 1, ptr %a1.first.addr.367
  %a1.last.addr.368 = getelementptr inbounds i32, ptr %a.bounds.slot.363, i32 1
  store i32 %t366, ptr %a1.last.addr.368
  %fat.data.369 = insertvalue {ptr, ptr} undef, ptr %t362, 0
  %fat.370 = insertvalue {ptr, ptr} %fat.data.369, ptr %a.bounds.slot.363, 1
  store {ptr, ptr} %fat.370, ptr %t371
  %t373 = getelementptr i8, ptr %this_s12239, i64 0
  %t374 = load i32, ptr %t373  ; instance discriminant
  %t375 = sext i32 %t374 to i64
  %t378 = add i64 0, 4
  %t381 = sext i64 1 to i128
  %t382 = sext i64 %t375 to i128
  %t383 = sub i128 %t382, %t381
  %t384 = add i128 %t383, 1
  %t385 = icmp sgt i128 %t381, %t382
  %t386 = select i1 %t385, i128 0, i128 %t384
  %t387 = trunc i128 %t386 to i64
  %t388 = mul i64 1, %t387
  %t389 = add i64 %t378, %t388
  %t390 = getelementptr i8, ptr %this_s12239, i64 %t389  ; placed field
  %t392 = load i32, ptr %t390
  store i32 %t392, ptr %t391  ; copy-in
  ; apply Level_Name (function)
  %t393 = load i8, ptr %at_level_s12240, !range !8
  %t394 = call {ptr, ptr} @sparrow__logs__level_name_s2601744239(i8 %t393)
  call void @sparrow__logs__put_s4114229120(ptr %t371, ptr %t391, {ptr, ptr} %t394)
  %t395 = load i32, ptr %t391  ; copy-out
  %t398 = icmp sge i32 %t395, 0
  %t399 = icmp sle i32 %t395, 2147483647
  %t400 = and i1 %t398, %t399
  br i1 %t400, label %L541, label %L540, !prof !1
L540:
  br label %L522  ; bound check
L541:
  store i32 %t395, ptr %t390  ; OUT param copy-back
  ; [sparrow-logs.adb:276:10]
  ; CALL Put
  ; apply Put (procedure)
  %t402 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t404 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t407 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t408 = load i32, ptr %t407  ; .Capacity
  %a1.first.addr.409 = getelementptr inbounds i32, ptr %a.bounds.slot.405, i32 0
  store i32 1, ptr %a1.first.addr.409
  %a1.last.addr.410 = getelementptr inbounds i32, ptr %a.bounds.slot.405, i32 1
  store i32 %t408, ptr %a1.last.addr.410
  %fat.data.411 = insertvalue {ptr, ptr} undef, ptr %t404, 0
  %fat.412 = insertvalue {ptr, ptr} %fat.data.411, ptr %a.bounds.slot.405, 1
  store {ptr, ptr} %fat.412, ptr %t413
  %t415 = getelementptr i8, ptr %this_s12239, i64 0
  %t416 = load i32, ptr %t415  ; instance discriminant
  %t417 = sext i32 %t416 to i64
  %t420 = add i64 0, 4
  %t423 = sext i64 1 to i128
  %t424 = sext i64 %t417 to i128
  %t425 = sub i128 %t424, %t423
  %t426 = add i128 %t425, 1
  %t427 = icmp sgt i128 %t423, %t424
  %t428 = select i1 %t427, i128 0, i128 %t426
  %t429 = trunc i128 %t428 to i64
  %t430 = mul i64 1, %t429
  %t431 = add i64 %t420, %t430
  %t432 = getelementptr i8, ptr %this_s12239, i64 %t431  ; placed field
  %t434 = load i32, ptr %t432
  store i32 %t434, ptr %t433  ; copy-in
  %t435 = getelementptr [13 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.436 = insertvalue {ptr, ptr} undef, ptr %t435, 0
  %fat.437 = insertvalue {ptr, ptr} %fat.data.436, ptr @.bnd30, 1
  call void @sparrow__logs__put_s4114229120(ptr %t413, ptr %t433, {ptr, ptr} %fat.437)
  %t438 = load i32, ptr %t433  ; copy-out
  %t441 = icmp sge i32 %t438, 0
  %t442 = icmp sle i32 %t438, 2147483647
  %t443 = and i1 %t441, %t442
  br i1 %t443, label %L543, label %L542, !prof !1
L542:
  br label %L522  ; bound check
L543:
  store i32 %t438, ptr %t432  ; OUT param copy-back
  ; [sparrow-logs.adb:277:10]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t445 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t447 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t450 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t451 = load i32, ptr %t450  ; .Capacity
  %a1.first.addr.452 = getelementptr inbounds i32, ptr %a.bounds.slot.448, i32 0
  store i32 1, ptr %a1.first.addr.452
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.slot.448, i32 1
  store i32 %t451, ptr %a1.last.addr.453
  %fat.data.454 = insertvalue {ptr, ptr} undef, ptr %t447, 0
  %fat.455 = insertvalue {ptr, ptr} %fat.data.454, ptr %a.bounds.slot.448, 1
  store {ptr, ptr} %fat.455, ptr %t456
  %t458 = getelementptr i8, ptr %this_s12239, i64 0
  %t459 = load i32, ptr %t458  ; instance discriminant
  %t460 = sext i32 %t459 to i64
  %t463 = add i64 0, 4
  %t466 = sext i64 1 to i128
  %t467 = sext i64 %t460 to i128
  %t468 = sub i128 %t467, %t466
  %t469 = add i128 %t468, 1
  %t470 = icmp sgt i128 %t466, %t467
  %t471 = select i1 %t470, i128 0, i128 %t469
  %t472 = trunc i128 %t471 to i64
  %t473 = mul i64 1, %t472
  %t474 = add i64 %t463, %t473
  %t475 = getelementptr i8, ptr %this_s12239, i64 %t474  ; placed field
  %t477 = load i32, ptr %t475
  store i32 %t477, ptr %t476  ; copy-in
  %t478 = load {ptr, ptr}, ptr %message_s12241
  call void @sparrow__logs__put_json_s4114229120(ptr %t456, ptr %t476, {ptr, ptr} %t478)
  %t479 = load i32, ptr %t476  ; copy-out
  %t482 = icmp sge i32 %t479, 0
  %t483 = icmp sle i32 %t479, 2147483647
  %t484 = and i1 %t482, %t483
  br i1 %t484, label %L545, label %L544, !prof !1
L544:
  br label %L522  ; bound check
L545:
  store i32 %t479, ptr %t475  ; OUT param copy-back
  ; [sparrow-logs.adb:278:10]
  ; CALL Put
  ; apply Put (procedure)
  %t486 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t488 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t491 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t492 = load i32, ptr %t491  ; .Capacity
  %a1.first.addr.493 = getelementptr inbounds i32, ptr %a.bounds.slot.489, i32 0
  store i32 1, ptr %a1.first.addr.493
  %a1.last.addr.494 = getelementptr inbounds i32, ptr %a.bounds.slot.489, i32 1
  store i32 %t492, ptr %a1.last.addr.494
  %fat.data.495 = insertvalue {ptr, ptr} undef, ptr %t488, 0
  %fat.496 = insertvalue {ptr, ptr} %fat.data.495, ptr %a.bounds.slot.489, 1
  store {ptr, ptr} %fat.496, ptr %t497
  %t499 = getelementptr i8, ptr %this_s12239, i64 0
  %t500 = load i32, ptr %t499  ; instance discriminant
  %t501 = sext i32 %t500 to i64
  %t504 = add i64 0, 4
  %t507 = sext i64 1 to i128
  %t508 = sext i64 %t501 to i128
  %t509 = sub i128 %t508, %t507
  %t510 = add i128 %t509, 1
  %t511 = icmp sgt i128 %t507, %t508
  %t512 = select i1 %t511, i128 0, i128 %t510
  %t513 = trunc i128 %t512 to i64
  %t514 = mul i64 1, %t513
  %t515 = add i64 %t504, %t514
  %t516 = getelementptr i8, ptr %this_s12239, i64 %t515  ; placed field
  %t518 = load i32, ptr %t516
  store i32 %t518, ptr %t517  ; copy-in
  %t519 = add i8 0, 34
  %t522 = zext i8 %t519 to i32
  %t523 = icmp sge i32 %t522, 0
  %t524 = icmp sle i32 %t522, 255
  %t525 = and i1 %t523, %t524
  br i1 %t525, label %L547, label %L546, !prof !1
L546:
  br label %L522  ; bound check
L547:
  call void @sparrow__logs__put_s2933835437(ptr %t497, ptr %t517, i8 %t519)
  %t526 = load i32, ptr %t517  ; copy-out
  %t529 = icmp sge i32 %t526, 0
  %t530 = icmp sle i32 %t526, 2147483647
  %t531 = and i1 %t529, %t530
  br i1 %t531, label %L549, label %L548, !prof !1
L548:
  br label %L522  ; bound check
L549:
  store i32 %t526, ptr %t516  ; OUT param copy-back
  br label %L531
L533:
  ; -- ELSE branch
  ; [sparrow-logs.adb:280:10]
  ; CALL Put
  ; apply Put (procedure)
  %t533 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t535 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t538 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t539 = load i32, ptr %t538  ; .Capacity
  %a1.first.addr.540 = getelementptr inbounds i32, ptr %a.bounds.slot.536, i32 0
  store i32 1, ptr %a1.first.addr.540
  %a1.last.addr.541 = getelementptr inbounds i32, ptr %a.bounds.slot.536, i32 1
  store i32 %t539, ptr %a1.last.addr.541
  %fat.data.542 = insertvalue {ptr, ptr} undef, ptr %t535, 0
  %fat.543 = insertvalue {ptr, ptr} %fat.data.542, ptr %a.bounds.slot.536, 1
  store {ptr, ptr} %fat.543, ptr %t544
  %t546 = getelementptr i8, ptr %this_s12239, i64 0
  %t547 = load i32, ptr %t546  ; instance discriminant
  %t548 = sext i32 %t547 to i64
  %t551 = add i64 0, 4
  %t554 = sext i64 1 to i128
  %t555 = sext i64 %t548 to i128
  %t556 = sub i128 %t555, %t554
  %t557 = add i128 %t556, 1
  %t558 = icmp sgt i128 %t554, %t555
  %t559 = select i1 %t558, i128 0, i128 %t557
  %t560 = trunc i128 %t559 to i64
  %t561 = mul i64 1, %t560
  %t562 = add i64 %t551, %t561
  %t563 = getelementptr i8, ptr %this_s12239, i64 %t562  ; placed field
  %t565 = load i32, ptr %t563
  store i32 %t565, ptr %t564  ; copy-in
  %t566 = call i192 @sparrow__logs__timestamp_s3376723893()
  store i192 %t566, ptr %t567, align 8
  %fat.data.568 = insertvalue {ptr, ptr} undef, ptr %t567, 0
  %fat.569 = insertvalue {ptr, ptr} %fat.data.568, ptr @.bnd31, 1
  call void @sparrow__logs__put_s4114229120(ptr %t544, ptr %t564, {ptr, ptr} %fat.569)
  %t570 = load i32, ptr %t564  ; copy-out
  %t573 = icmp sge i32 %t570, 0
  %t574 = icmp sle i32 %t570, 2147483647
  %t575 = and i1 %t573, %t574
  br i1 %t575, label %L551, label %L550, !prof !1
L550:
  br label %L522  ; bound check
L551:
  store i32 %t570, ptr %t563  ; OUT param copy-back
  ; [sparrow-logs.adb:281:10]
  ; CALL Put
  ; apply Put (procedure)
  %t577 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t579 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t582 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t583 = load i32, ptr %t582  ; .Capacity
  %a1.first.addr.584 = getelementptr inbounds i32, ptr %a.bounds.slot.580, i32 0
  store i32 1, ptr %a1.first.addr.584
  %a1.last.addr.585 = getelementptr inbounds i32, ptr %a.bounds.slot.580, i32 1
  store i32 %t583, ptr %a1.last.addr.585
  %fat.data.586 = insertvalue {ptr, ptr} undef, ptr %t579, 0
  %fat.587 = insertvalue {ptr, ptr} %fat.data.586, ptr %a.bounds.slot.580, 1
  store {ptr, ptr} %fat.587, ptr %t588
  %t590 = getelementptr i8, ptr %this_s12239, i64 0
  %t591 = load i32, ptr %t590  ; instance discriminant
  %t592 = sext i32 %t591 to i64
  %t595 = add i64 0, 4
  %t598 = sext i64 1 to i128
  %t599 = sext i64 %t592 to i128
  %t600 = sub i128 %t599, %t598
  %t601 = add i128 %t600, 1
  %t602 = icmp sgt i128 %t598, %t599
  %t603 = select i1 %t602, i128 0, i128 %t601
  %t604 = trunc i128 %t603 to i64
  %t605 = mul i64 1, %t604
  %t606 = add i64 %t595, %t605
  %t607 = getelementptr i8, ptr %this_s12239, i64 %t606  ; placed field
  %t609 = load i32, ptr %t607
  store i32 %t609, ptr %t608  ; copy-in
  %t610 = add i8 0, 32
  %t613 = zext i8 %t610 to i32
  %t614 = icmp sge i32 %t613, 0
  %t615 = icmp sle i32 %t613, 255
  %t616 = and i1 %t614, %t615
  br i1 %t616, label %L553, label %L552, !prof !1
L552:
  br label %L522  ; bound check
L553:
  call void @sparrow__logs__put_s2933835437(ptr %t588, ptr %t608, i8 %t610)
  %t617 = load i32, ptr %t608  ; copy-out
  %t620 = icmp sge i32 %t617, 0
  %t621 = icmp sle i32 %t617, 2147483647
  %t622 = and i1 %t620, %t621
  br i1 %t622, label %L555, label %L554, !prof !1
L554:
  br label %L522  ; bound check
L555:
  store i32 %t617, ptr %t607  ; OUT param copy-back
  ; [sparrow-logs.adb:282:10]
  ; CALL Put
  ; apply Put (procedure)
  %t624 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t626 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t629 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t630 = load i32, ptr %t629  ; .Capacity
  %a1.first.addr.631 = getelementptr inbounds i32, ptr %a.bounds.slot.627, i32 0
  store i32 1, ptr %a1.first.addr.631
  %a1.last.addr.632 = getelementptr inbounds i32, ptr %a.bounds.slot.627, i32 1
  store i32 %t630, ptr %a1.last.addr.632
  %fat.data.633 = insertvalue {ptr, ptr} undef, ptr %t626, 0
  %fat.634 = insertvalue {ptr, ptr} %fat.data.633, ptr %a.bounds.slot.627, 1
  store {ptr, ptr} %fat.634, ptr %t635
  %t637 = getelementptr i8, ptr %this_s12239, i64 0
  %t638 = load i32, ptr %t637  ; instance discriminant
  %t639 = sext i32 %t638 to i64
  %t642 = add i64 0, 4
  %t645 = sext i64 1 to i128
  %t646 = sext i64 %t639 to i128
  %t647 = sub i128 %t646, %t645
  %t648 = add i128 %t647, 1
  %t649 = icmp sgt i128 %t645, %t646
  %t650 = select i1 %t649, i128 0, i128 %t648
  %t651 = trunc i128 %t650 to i64
  %t652 = mul i64 1, %t651
  %t653 = add i64 %t642, %t652
  %t654 = getelementptr i8, ptr %this_s12239, i64 %t653  ; placed field
  %t656 = load i32, ptr %t654
  store i32 %t656, ptr %t655  ; copy-in
  ; apply Level_Columns (symbol)
  %t658 = load i8, ptr %at_level_s12240, !range !8
  %t659 = sext i8 %t658 to i32
  %t660 = zext i32 %t659 to i64
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr @sparrow__logs__level_columns, i64 %t660  ; &A (I) (composite component)
  %fat.data.662 = insertvalue {ptr, ptr} undef, ptr %a.elt.addr, 0
  %fat.663 = insertvalue {ptr, ptr} %fat.data.662, ptr @.bnd32, 1
  call void @sparrow__logs__put_s4114229120(ptr %t635, ptr %t655, {ptr, ptr} %fat.663)
  %t664 = load i32, ptr %t655  ; copy-out
  %t667 = icmp sge i32 %t664, 0
  %t668 = icmp sle i32 %t664, 2147483647
  %t669 = and i1 %t667, %t668
  br i1 %t669, label %L557, label %L556, !prof !1
L556:
  br label %L522  ; bound check
L557:
  store i32 %t664, ptr %t654  ; OUT param copy-back
  ; [sparrow-logs.adb:283:10]
  ; CALL Put_Message
  ; apply Put_Message (procedure)
  %t671 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t673 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t676 = getelementptr i8, ptr %this_s12239, i64 0  ; field
  %t677 = load i32, ptr %t676  ; .Capacity
  %a1.first.addr.678 = getelementptr inbounds i32, ptr %a.bounds.slot.674, i32 0
  store i32 1, ptr %a1.first.addr.678
  %a1.last.addr.679 = getelementptr inbounds i32, ptr %a.bounds.slot.674, i32 1
  store i32 %t677, ptr %a1.last.addr.679
  %fat.data.680 = insertvalue {ptr, ptr} undef, ptr %t673, 0
  %fat.681 = insertvalue {ptr, ptr} %fat.data.680, ptr %a.bounds.slot.674, 1
  store {ptr, ptr} %fat.681, ptr %t682
  %t684 = getelementptr i8, ptr %this_s12239, i64 0
  %t685 = load i32, ptr %t684  ; instance discriminant
  %t686 = sext i32 %t685 to i64
  %t689 = add i64 0, 4
  %t692 = sext i64 1 to i128
  %t693 = sext i64 %t686 to i128
  %t694 = sub i128 %t693, %t692
  %t695 = add i128 %t694, 1
  %t696 = icmp sgt i128 %t692, %t693
  %t697 = select i1 %t696, i128 0, i128 %t695
  %t698 = trunc i128 %t697 to i64
  %t699 = mul i64 1, %t698
  %t700 = add i64 %t689, %t699
  %t701 = getelementptr i8, ptr %this_s12239, i64 %t700  ; placed field
  %t703 = load i32, ptr %t701
  store i32 %t703, ptr %t702  ; copy-in
  %t704 = load {ptr, ptr}, ptr %message_s12241
  call void @sparrow__logs__put_message_s4114229120(ptr %t682, ptr %t702, {ptr, ptr} %t704)
  %t705 = load i32, ptr %t702  ; copy-out
  %t708 = icmp sge i32 %t705, 0
  %t709 = icmp sle i32 %t705, 2147483647
  %t710 = and i1 %t708, %t709
  br i1 %t710, label %L559, label %L558, !prof !1
L558:
  br label %L522  ; bound check
L559:
  store i32 %t705, ptr %t701  ; OUT param copy-back
  br label %L531
  ; -- END IF
L531:
  %ss.mark.held.711 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.711)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Room_For
  ; [sparrow-logs.adb:288:4]
; ============================================================
define i8 @sparrow__logs__room_for_s3234037880(ptr nonnull noalias nocapture %p0, i32 %p1, i32 %p2) {
entry:
  %name_length_s12244 = alloca i32
  %value_length_s12245 = alloca i32
  %this_s12243 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %name_length_s12244
  store i32 %p2, ptr %value_length_s12245
  ; [sparrow-logs.adb:289:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12243, i64 0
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
  %t22 = add i64 %t11, %t21
  %t24 = add i64 %t22, 4
  %t26 = add i64 %t24, 1
  %t27 = getelementptr i8, ptr %this_s12243, i64 %t26  ; placed field
  %t28 = load i8, ptr %t27  ; .Active
  %t30 = icmp ne i8 %t28, 0
  %t31 = xor i1 %t30, 1
  %t29 = zext i1 %t31 to i8
  %t32 = icmp ne i8 %t29, 0
  br i1 %t32, label %L563, label %L564  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L563:
  ; [sparrow-logs.adb:290:10]
  ; RETURN from Room_For
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0

  ; -- ELSIF #1
  ; [sparrow-logs.adb:291:7]
L564:
  %t35 = getelementptr i8, ptr %this_s12243, i64 0
  %t36 = load i32, ptr %t35  ; instance discriminant
  %t37 = sext i32 %t36 to i64
  %t40 = add i64 0, 4
  %t43 = sext i64 1 to i128
  %t44 = sext i64 %t37 to i128
  %t45 = sub i128 %t44, %t43
  %t46 = add i128 %t45, 1
  %t47 = icmp sgt i128 %t43, %t44
  %t48 = select i1 %t47, i128 0, i128 %t46
  %t49 = trunc i128 %t48 to i64
  %t50 = mul i64 1, %t49
  %t51 = add i64 %t40, %t50
  %t52 = getelementptr i8, ptr %this_s12243, i64 %t51  ; placed field
  %t53 = load i32, ptr %t52  ; .Last
  %t54 = add i32 0, 8
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L565, label %L566, !prof !0
L565:
  br label %L567
L567:
  %t59 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t59)  ; arithmetic overflow
  unreachable
L566:
  %t60 = add i32 0, 6
  %t61 = load i32, ptr %name_length_s12244, !range !9
  %t62 = load i32, ptr %value_length_s12245, !range !9
  %t64 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t61, i32 %t62)
  %t65 = extractvalue {i32, i1} %t64, 0
  %t66 = extractvalue {i32, i1} %t64, 1
  br i1 %t66, label %L568, label %L569, !prof !0
L568:
  br label %L567  ; arithmetic overflow
L569:
  %t68 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t60, i32 %t65)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L570, label %L571, !prof !0
L570:
  br label %L567  ; arithmetic overflow
L571:
  %t72 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t57, i32 %t69)
  %t73 = extractvalue {i32, i1} %t72, 0
  %t74 = extractvalue {i32, i1} %t72, 1
  br i1 %t74, label %L572, label %L573, !prof !0
L572:
  br label %L567  ; arithmetic overflow
L573:
  %t77 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t73, i32 32)
  %t78 = extractvalue {i32, i1} %t77, 0
  %t79 = extractvalue {i32, i1} %t77, 1
  br i1 %t79, label %L574, label %L575, !prof !0
L574:
  br label %L567  ; arithmetic overflow
L575:
  %t81 = getelementptr i8, ptr %this_s12243, i64 0  ; field
  %t82 = load i32, ptr %t81  ; .Capacity
  %t83 = icmp sgt i32 %t78, %t82
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L576, label %L577  ; ELSIF cond
L576:
  ; [sparrow-logs.adb:292:10]
  ; ASSIGN .Truncated :=
  %t87 = getelementptr i8, ptr %this_s12243, i64 0
  %t88 = load i32, ptr %t87  ; instance discriminant
  %t89 = sext i32 %t88 to i64
  %t92 = add i64 0, 4
  %t95 = sext i64 1 to i128
  %t96 = sext i64 %t89 to i128
  %t97 = sub i128 %t96, %t95
  %t98 = add i128 %t97, 1
  %t99 = icmp sgt i128 %t95, %t96
  %t100 = select i1 %t99, i128 0, i128 %t98
  %t101 = trunc i128 %t100 to i64
  %t102 = mul i64 1, %t101
  %t103 = add i64 %t92, %t102
  %t105 = add i64 %t103, 4
  %t107 = add i64 %t105, 1
  %t109 = add i64 %t107, 1
  %t111 = add i64 %t109, 1
  %t112 = getelementptr i8, ptr %this_s12243, i64 %t111  ; placed field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t112  ; assignment
  ; [sparrow-logs.adb:293:10]
  ; RETURN from Room_For
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L577:
  br label %L562
  ; -- END IF
L562:
  ; [sparrow-logs.adb:295:7]
  ; RETURN from Room_For
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; PROCEDURE Put_Name
  ; [sparrow-logs.adb:298:4]
; ============================================================
define void @sparrow__logs__put_name_s3813611209(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1) {
entry:
  %name_s12248 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t44 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t64 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.80 = alloca [2 x i32]  ; bounds for 1 dims
  %t88 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t108 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.121 = alloca [2 x i32]  ; bounds for 1 dims
  %t129 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t149 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.164 = alloca [2 x i32]  ; bounds for 1 dims
  %t172 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t192 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.211 = alloca [2 x i32]  ; bounds for 1 dims
  %t219 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t239 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.252 = alloca [2 x i32]  ; bounds for 1 dims
  %t260 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t280 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L579, label %L578, !prof !1  ; stack extent probe
L578:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L579
L579:
  %this_s12247 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12248
  ; [sparrow-logs.adb:299:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12247, i64 0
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
  %t22 = add i64 %t11, %t21
  %t24 = add i64 %t22, 4
  %t26 = add i64 %t24, 1
  %t28 = add i64 %t26, 1
  %t29 = getelementptr i8, ptr %this_s12247, i64 %t28  ; placed field
  %t30 = load i8, ptr %t29  ; .As_Json
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L581, label %L582  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L581:
  ; [sparrow-logs.adb:300:10]
  ; CALL Put
  ; apply Put (procedure)
  %t33 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t35 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t38 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t39 = load i32, ptr %t38  ; .Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t39, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t44
  %t46 = getelementptr i8, ptr %this_s12247, i64 0
  %t47 = load i32, ptr %t46  ; instance discriminant
  %t48 = sext i32 %t47 to i64
  %t51 = add i64 0, 4
  %t54 = sext i64 1 to i128
  %t55 = sext i64 %t48 to i128
  %t56 = sub i128 %t55, %t54
  %t57 = add i128 %t56, 1
  %t58 = icmp sgt i128 %t54, %t55
  %t59 = select i1 %t58, i128 0, i128 %t57
  %t60 = trunc i128 %t59 to i64
  %t61 = mul i64 1, %t60
  %t62 = add i64 %t51, %t61
  %t63 = getelementptr i8, ptr %this_s12247, i64 %t62  ; placed field
  %t65 = load i32, ptr %t63
  store i32 %t65, ptr %t64  ; copy-in
  %t66 = getelementptr [2 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd33, 1
  call void @sparrow__logs__put_s4114229120(ptr %t44, ptr %t64, {ptr, ptr} %fat.68)
  %t69 = load i32, ptr %t64  ; copy-out
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L584, label %L583, !prof !1
L583:
  br label %L585
L585:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; bound check
  unreachable
L584:
  store i32 %t69, ptr %t63  ; OUT param copy-back
  ; [sparrow-logs.adb:301:10]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t77 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t79 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t82 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t83 = load i32, ptr %t82  ; .Capacity
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot.80, i32 0
  store i32 1, ptr %a1.first.addr.84
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot.80, i32 1
  store i32 %t83, ptr %a1.last.addr.85
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr %a.bounds.slot.80, 1
  store {ptr, ptr} %fat.87, ptr %t88
  %t90 = getelementptr i8, ptr %this_s12247, i64 0
  %t91 = load i32, ptr %t90  ; instance discriminant
  %t92 = sext i32 %t91 to i64
  %t95 = add i64 0, 4
  %t98 = sext i64 1 to i128
  %t99 = sext i64 %t92 to i128
  %t100 = sub i128 %t99, %t98
  %t101 = add i128 %t100, 1
  %t102 = icmp sgt i128 %t98, %t99
  %t103 = select i1 %t102, i128 0, i128 %t101
  %t104 = trunc i128 %t103 to i64
  %t105 = mul i64 1, %t104
  %t106 = add i64 %t95, %t105
  %t107 = getelementptr i8, ptr %this_s12247, i64 %t106  ; placed field
  %t109 = load i32, ptr %t107
  store i32 %t109, ptr %t108  ; copy-in
  %t110 = load {ptr, ptr}, ptr %name_s12248
  call void @sparrow__logs__put_json_s4114229120(ptr %t88, ptr %t108, {ptr, ptr} %t110)
  %t111 = load i32, ptr %t108  ; copy-out
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L587, label %L586, !prof !1
L586:
  br label %L585  ; bound check
L587:
  store i32 %t111, ptr %t107  ; OUT param copy-back
  ; [sparrow-logs.adb:302:10]
  ; CALL Put
  ; apply Put (procedure)
  %t118 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t120 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t123 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t124 = load i32, ptr %t123  ; .Capacity
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.slot.121, i32 0
  store i32 1, ptr %a1.first.addr.125
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.slot.121, i32 1
  store i32 %t124, ptr %a1.last.addr.126
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr %a.bounds.slot.121, 1
  store {ptr, ptr} %fat.128, ptr %t129
  %t131 = getelementptr i8, ptr %this_s12247, i64 0
  %t132 = load i32, ptr %t131  ; instance discriminant
  %t133 = sext i32 %t132 to i64
  %t136 = add i64 0, 4
  %t139 = sext i64 1 to i128
  %t140 = sext i64 %t133 to i128
  %t141 = sub i128 %t140, %t139
  %t142 = add i128 %t141, 1
  %t143 = icmp sgt i128 %t139, %t140
  %t144 = select i1 %t143, i128 0, i128 %t142
  %t145 = trunc i128 %t144 to i64
  %t146 = mul i64 1, %t145
  %t147 = add i64 %t136, %t146
  %t148 = getelementptr i8, ptr %this_s12247, i64 %t147  ; placed field
  %t150 = load i32, ptr %t148
  store i32 %t150, ptr %t149  ; copy-in
  %t151 = getelementptr [2 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd34, 1
  call void @sparrow__logs__put_s4114229120(ptr %t129, ptr %t149, {ptr, ptr} %fat.153)
  %t154 = load i32, ptr %t149  ; copy-out
  %t157 = icmp sge i32 %t154, 0
  %t158 = icmp sle i32 %t154, 2147483647
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L589, label %L588, !prof !1
L588:
  br label %L585  ; bound check
L589:
  store i32 %t154, ptr %t148  ; OUT param copy-back
  br label %L580
L582:
  ; -- ELSE branch
  ; [sparrow-logs.adb:304:10]
  ; CALL Put
  ; apply Put (procedure)
  %t161 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t163 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t166 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t167 = load i32, ptr %t166  ; .Capacity
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.slot.164, i32 0
  store i32 1, ptr %a1.first.addr.168
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.slot.164, i32 1
  store i32 %t167, ptr %a1.last.addr.169
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr %a.bounds.slot.164, 1
  store {ptr, ptr} %fat.171, ptr %t172
  %t174 = getelementptr i8, ptr %this_s12247, i64 0
  %t175 = load i32, ptr %t174  ; instance discriminant
  %t176 = sext i32 %t175 to i64
  %t179 = add i64 0, 4
  %t182 = sext i64 1 to i128
  %t183 = sext i64 %t176 to i128
  %t184 = sub i128 %t183, %t182
  %t185 = add i128 %t184, 1
  %t186 = icmp sgt i128 %t182, %t183
  %t187 = select i1 %t186, i128 0, i128 %t185
  %t188 = trunc i128 %t187 to i64
  %t189 = mul i64 1, %t188
  %t190 = add i64 %t179, %t189
  %t191 = getelementptr i8, ptr %this_s12247, i64 %t190  ; placed field
  %t193 = load i32, ptr %t191
  store i32 %t193, ptr %t192  ; copy-in
  %t194 = add i8 0, 32
  %t197 = zext i8 %t194 to i32
  %t198 = icmp sge i32 %t197, 0
  %t199 = icmp sle i32 %t197, 255
  %t200 = and i1 %t198, %t199
  br i1 %t200, label %L591, label %L590, !prof !1
L590:
  br label %L585  ; bound check
L591:
  call void @sparrow__logs__put_s2933835437(ptr %t172, ptr %t192, i8 %t194)
  %t201 = load i32, ptr %t192  ; copy-out
  %t204 = icmp sge i32 %t201, 0
  %t205 = icmp sle i32 %t201, 2147483647
  %t206 = and i1 %t204, %t205
  br i1 %t206, label %L593, label %L592, !prof !1
L592:
  br label %L585  ; bound check
L593:
  store i32 %t201, ptr %t191  ; OUT param copy-back
  ; [sparrow-logs.adb:305:10]
  ; CALL Put_Text_Value
  ; apply Put_Text_Value (procedure)
  %t208 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t210 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t213 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t214 = load i32, ptr %t213  ; .Capacity
  %a1.first.addr.215 = getelementptr inbounds i32, ptr %a.bounds.slot.211, i32 0
  store i32 1, ptr %a1.first.addr.215
  %a1.last.addr.216 = getelementptr inbounds i32, ptr %a.bounds.slot.211, i32 1
  store i32 %t214, ptr %a1.last.addr.216
  %fat.data.217 = insertvalue {ptr, ptr} undef, ptr %t210, 0
  %fat.218 = insertvalue {ptr, ptr} %fat.data.217, ptr %a.bounds.slot.211, 1
  store {ptr, ptr} %fat.218, ptr %t219
  %t221 = getelementptr i8, ptr %this_s12247, i64 0
  %t222 = load i32, ptr %t221  ; instance discriminant
  %t223 = sext i32 %t222 to i64
  %t226 = add i64 0, 4
  %t229 = sext i64 1 to i128
  %t230 = sext i64 %t223 to i128
  %t231 = sub i128 %t230, %t229
  %t232 = add i128 %t231, 1
  %t233 = icmp sgt i128 %t229, %t230
  %t234 = select i1 %t233, i128 0, i128 %t232
  %t235 = trunc i128 %t234 to i64
  %t236 = mul i64 1, %t235
  %t237 = add i64 %t226, %t236
  %t238 = getelementptr i8, ptr %this_s12247, i64 %t237  ; placed field
  %t240 = load i32, ptr %t238
  store i32 %t240, ptr %t239  ; copy-in
  %t241 = load {ptr, ptr}, ptr %name_s12248
  call void @sparrow__logs__put_text_value_s4114229120(ptr %t219, ptr %t239, {ptr, ptr} %t241)
  %t242 = load i32, ptr %t239  ; copy-out
  %t245 = icmp sge i32 %t242, 0
  %t246 = icmp sle i32 %t242, 2147483647
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L595, label %L594, !prof !1
L594:
  br label %L585  ; bound check
L595:
  store i32 %t242, ptr %t238  ; OUT param copy-back
  ; [sparrow-logs.adb:306:10]
  ; CALL Put
  ; apply Put (procedure)
  %t249 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t251 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t254 = getelementptr i8, ptr %this_s12247, i64 0  ; field
  %t255 = load i32, ptr %t254  ; .Capacity
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.slot.252, i32 0
  store i32 1, ptr %a1.first.addr.256
  %a1.last.addr.257 = getelementptr inbounds i32, ptr %a.bounds.slot.252, i32 1
  store i32 %t255, ptr %a1.last.addr.257
  %fat.data.258 = insertvalue {ptr, ptr} undef, ptr %t251, 0
  %fat.259 = insertvalue {ptr, ptr} %fat.data.258, ptr %a.bounds.slot.252, 1
  store {ptr, ptr} %fat.259, ptr %t260
  %t262 = getelementptr i8, ptr %this_s12247, i64 0
  %t263 = load i32, ptr %t262  ; instance discriminant
  %t264 = sext i32 %t263 to i64
  %t267 = add i64 0, 4
  %t270 = sext i64 1 to i128
  %t271 = sext i64 %t264 to i128
  %t272 = sub i128 %t271, %t270
  %t273 = add i128 %t272, 1
  %t274 = icmp sgt i128 %t270, %t271
  %t275 = select i1 %t274, i128 0, i128 %t273
  %t276 = trunc i128 %t275 to i64
  %t277 = mul i64 1, %t276
  %t278 = add i64 %t267, %t277
  %t279 = getelementptr i8, ptr %this_s12247, i64 %t278  ; placed field
  %t281 = load i32, ptr %t279
  store i32 %t281, ptr %t280  ; copy-in
  %t282 = add i8 0, 61
  %t285 = zext i8 %t282 to i32
  %t286 = icmp sge i32 %t285, 0
  %t287 = icmp sle i32 %t285, 255
  %t288 = and i1 %t286, %t287
  br i1 %t288, label %L597, label %L596, !prof !1
L596:
  br label %L585  ; bound check
L597:
  call void @sparrow__logs__put_s2933835437(ptr %t260, ptr %t280, i8 %t282)
  %t289 = load i32, ptr %t280  ; copy-out
  %t292 = icmp sge i32 %t289, 0
  %t293 = icmp sle i32 %t289, 2147483647
  %t294 = and i1 %t292, %t293
  br i1 %t294, label %L599, label %L598, !prof !1
L598:
  br label %L585  ; bound check
L599:
  store i32 %t289, ptr %t279  ; OUT param copy-back
  br label %L580
  ; -- END IF
L580:
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-logs.adb:310:4]
; ============================================================
define void @sparrow__logs__add_s4075418929(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %name_s12250 = alloca {ptr, ptr}
  %value_s12251 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t92 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t112 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.131 = alloca [2 x i32]  ; bounds for 1 dims
  %t139 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t159 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.172 = alloca [2 x i32]  ; bounds for 1 dims
  %t180 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t200 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.219 = alloca [2 x i32]  ; bounds for 1 dims
  %t227 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t247 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L601, label %L600, !prof !1  ; stack extent probe
L600:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L601
L601:
  %this_s12249 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12250
  store {ptr, ptr} %p2, ptr %value_s12251
  ; [sparrow-logs.adb:311:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Room_For (function)
  %t7 = load {ptr, ptr}, ptr %name_s12250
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
  br i1 %t25, label %L604, label %L603, !prof !1
L603:
  br label %L605
L605:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L604:
  %t27 = trunc i64 %t18 to i32
  %t29 = load {ptr, ptr}, ptr %value_s12251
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
  %t43 = sext i32 0 to i64
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sge i64 %t40, %t43
  %t46 = icmp sle i64 %t40, %t44
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L607, label %L606, !prof !1
L606:
  br label %L605  ; bound check
L607:
  %t48 = trunc i64 %t40 to i32
  %t49 = call i8 @sparrow__logs__room_for_s3234037880(ptr %this_s12249, i32 %t27, i32 %t48)
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L608, label %L609  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L608:
  ; [sparrow-logs.adb:312:10]
  ; CALL Put_Name
  ; apply Put_Name (procedure)
  %t52 = load {ptr, ptr}, ptr %name_s12250
  call void @sparrow__logs__put_name_s3813611209(ptr %this_s12249, {ptr, ptr} %t52)
  ; [sparrow-logs.adb:313:10]
  ; IF statement
  ; -- evaluate condition
  %t54 = getelementptr i8, ptr %this_s12249, i64 0
  %t55 = load i32, ptr %t54  ; instance discriminant
  %t56 = sext i32 %t55 to i64
  %t59 = add i64 0, 4
  %t62 = sext i64 1 to i128
  %t63 = sext i64 %t56 to i128
  %t64 = sub i128 %t63, %t62
  %t65 = add i128 %t64, 1
  %t66 = icmp sgt i128 %t62, %t63
  %t67 = select i1 %t66, i128 0, i128 %t65
  %t68 = trunc i128 %t67 to i64
  %t69 = mul i64 1, %t68
  %t70 = add i64 %t59, %t69
  %t72 = add i64 %t70, 4
  %t74 = add i64 %t72, 1
  %t76 = add i64 %t74, 1
  %t77 = getelementptr i8, ptr %this_s12249, i64 %t76  ; placed field
  %t78 = load i8, ptr %t77  ; .As_Json
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L611, label %L612  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L611:
  ; [sparrow-logs.adb:314:13]
  ; CALL Put
  ; apply Put (procedure)
  %t81 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t83 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t86 = getelementptr i8, ptr %this_s12249, i64 0  ; field
  %t87 = load i32, ptr %t86  ; .Capacity
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.88
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t87, ptr %a1.last.addr.89
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t83, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t92
  %t94 = getelementptr i8, ptr %this_s12249, i64 0
  %t95 = load i32, ptr %t94  ; instance discriminant
  %t96 = sext i32 %t95 to i64
  %t99 = add i64 0, 4
  %t102 = sext i64 1 to i128
  %t103 = sext i64 %t96 to i128
  %t104 = sub i128 %t103, %t102
  %t105 = add i128 %t104, 1
  %t106 = icmp sgt i128 %t102, %t103
  %t107 = select i1 %t106, i128 0, i128 %t105
  %t108 = trunc i128 %t107 to i64
  %t109 = mul i64 1, %t108
  %t110 = add i64 %t99, %t109
  %t111 = getelementptr i8, ptr %this_s12249, i64 %t110  ; placed field
  %t113 = load i32, ptr %t111
  store i32 %t113, ptr %t112  ; copy-in
  %t114 = add i8 0, 34
  %t117 = zext i8 %t114 to i32
  %t118 = icmp sge i32 %t117, 0
  %t119 = icmp sle i32 %t117, 255
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L614, label %L613, !prof !1
L613:
  br label %L605  ; bound check
L614:
  call void @sparrow__logs__put_s2933835437(ptr %t92, ptr %t112, i8 %t114)
  %t121 = load i32, ptr %t112  ; copy-out
  %t124 = icmp sge i32 %t121, 0
  %t125 = icmp sle i32 %t121, 2147483647
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L616, label %L615, !prof !1
L615:
  br label %L605  ; bound check
L616:
  store i32 %t121, ptr %t111  ; OUT param copy-back
  ; [sparrow-logs.adb:315:13]
  ; CALL Put_Json
  ; apply Put_Json (procedure)
  %t128 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t130 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t133 = getelementptr i8, ptr %this_s12249, i64 0  ; field
  %t134 = load i32, ptr %t133  ; .Capacity
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.slot.131, i32 0
  store i32 1, ptr %a1.first.addr.135
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.slot.131, i32 1
  store i32 %t134, ptr %a1.last.addr.136
  %fat.data.137 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.138 = insertvalue {ptr, ptr} %fat.data.137, ptr %a.bounds.slot.131, 1
  store {ptr, ptr} %fat.138, ptr %t139
  %t141 = getelementptr i8, ptr %this_s12249, i64 0
  %t142 = load i32, ptr %t141  ; instance discriminant
  %t143 = sext i32 %t142 to i64
  %t146 = add i64 0, 4
  %t149 = sext i64 1 to i128
  %t150 = sext i64 %t143 to i128
  %t151 = sub i128 %t150, %t149
  %t152 = add i128 %t151, 1
  %t153 = icmp sgt i128 %t149, %t150
  %t154 = select i1 %t153, i128 0, i128 %t152
  %t155 = trunc i128 %t154 to i64
  %t156 = mul i64 1, %t155
  %t157 = add i64 %t146, %t156
  %t158 = getelementptr i8, ptr %this_s12249, i64 %t157  ; placed field
  %t160 = load i32, ptr %t158
  store i32 %t160, ptr %t159  ; copy-in
  %t161 = load {ptr, ptr}, ptr %value_s12251
  call void @sparrow__logs__put_json_s4114229120(ptr %t139, ptr %t159, {ptr, ptr} %t161)
  %t162 = load i32, ptr %t159  ; copy-out
  %t165 = icmp sge i32 %t162, 0
  %t166 = icmp sle i32 %t162, 2147483647
  %t167 = and i1 %t165, %t166
  br i1 %t167, label %L618, label %L617, !prof !1
L617:
  br label %L605  ; bound check
L618:
  store i32 %t162, ptr %t158  ; OUT param copy-back
  ; [sparrow-logs.adb:316:13]
  ; CALL Put
  ; apply Put (procedure)
  %t169 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t171 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t174 = getelementptr i8, ptr %this_s12249, i64 0  ; field
  %t175 = load i32, ptr %t174  ; .Capacity
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.slot.172, i32 0
  store i32 1, ptr %a1.first.addr.176
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.slot.172, i32 1
  store i32 %t175, ptr %a1.last.addr.177
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.slot.172, 1
  store {ptr, ptr} %fat.179, ptr %t180
  %t182 = getelementptr i8, ptr %this_s12249, i64 0
  %t183 = load i32, ptr %t182  ; instance discriminant
  %t184 = sext i32 %t183 to i64
  %t187 = add i64 0, 4
  %t190 = sext i64 1 to i128
  %t191 = sext i64 %t184 to i128
  %t192 = sub i128 %t191, %t190
  %t193 = add i128 %t192, 1
  %t194 = icmp sgt i128 %t190, %t191
  %t195 = select i1 %t194, i128 0, i128 %t193
  %t196 = trunc i128 %t195 to i64
  %t197 = mul i64 1, %t196
  %t198 = add i64 %t187, %t197
  %t199 = getelementptr i8, ptr %this_s12249, i64 %t198  ; placed field
  %t201 = load i32, ptr %t199
  store i32 %t201, ptr %t200  ; copy-in
  %t202 = add i8 0, 34
  %t205 = zext i8 %t202 to i32
  %t206 = icmp sge i32 %t205, 0
  %t207 = icmp sle i32 %t205, 255
  %t208 = and i1 %t206, %t207
  br i1 %t208, label %L620, label %L619, !prof !1
L619:
  br label %L605  ; bound check
L620:
  call void @sparrow__logs__put_s2933835437(ptr %t180, ptr %t200, i8 %t202)
  %t209 = load i32, ptr %t200  ; copy-out
  %t212 = icmp sge i32 %t209, 0
  %t213 = icmp sle i32 %t209, 2147483647
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L622, label %L621, !prof !1
L621:
  br label %L605  ; bound check
L622:
  store i32 %t209, ptr %t199  ; OUT param copy-back
  br label %L610
L612:
  ; -- ELSE branch
  ; [sparrow-logs.adb:318:13]
  ; CALL Put_Text_Value
  ; apply Put_Text_Value (procedure)
  %t216 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t218 = getelementptr i8, ptr %this_s12249, i64 4  ; field
  %t221 = getelementptr i8, ptr %this_s12249, i64 0  ; field
  %t222 = load i32, ptr %t221  ; .Capacity
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 0
  store i32 1, ptr %a1.first.addr.223
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.slot.219, i32 1
  store i32 %t222, ptr %a1.last.addr.224
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr %t218, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr %a.bounds.slot.219, 1
  store {ptr, ptr} %fat.226, ptr %t227
  %t229 = getelementptr i8, ptr %this_s12249, i64 0
  %t230 = load i32, ptr %t229  ; instance discriminant
  %t231 = sext i32 %t230 to i64
  %t234 = add i64 0, 4
  %t237 = sext i64 1 to i128
  %t238 = sext i64 %t231 to i128
  %t239 = sub i128 %t238, %t237
  %t240 = add i128 %t239, 1
  %t241 = icmp sgt i128 %t237, %t238
  %t242 = select i1 %t241, i128 0, i128 %t240
  %t243 = trunc i128 %t242 to i64
  %t244 = mul i64 1, %t243
  %t245 = add i64 %t234, %t244
  %t246 = getelementptr i8, ptr %this_s12249, i64 %t245  ; placed field
  %t248 = load i32, ptr %t246
  store i32 %t248, ptr %t247  ; copy-in
  %t249 = load {ptr, ptr}, ptr %value_s12251
  call void @sparrow__logs__put_text_value_s4114229120(ptr %t227, ptr %t247, {ptr, ptr} %t249)
  %t250 = load i32, ptr %t247  ; copy-out
  %t253 = icmp sge i32 %t250, 0
  %t254 = icmp sle i32 %t250, 2147483647
  %t255 = and i1 %t253, %t254
  br i1 %t255, label %L624, label %L623, !prof !1
L623:
  br label %L605  ; bound check
L624:
  store i32 %t250, ptr %t246  ; OUT param copy-back
  br label %L610
  ; -- END IF
L610:
  br label %L602
L609:
  br label %L602
  ; -- END IF
L602:
  ret void
}


; ============================================================
; PROCEDURE Add_Number
  ; [sparrow-logs.adb:323:4]
; ============================================================
define void @sparrow__logs__add_number_s4075418929(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %name_s12254 = alloca {ptr, ptr}
  %image_s12255 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t65 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t85 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L626, label %L625, !prof !1  ; stack extent probe
L625:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L626
L626:
  %this_s12253 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12254
  store {ptr, ptr} %p2, ptr %image_s12255
  ; [sparrow-logs.adb:324:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Room_For (function)
  %t7 = load {ptr, ptr}, ptr %name_s12254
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
  br i1 %t25, label %L629, label %L628, !prof !1
L628:
  br label %L630
L630:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L629:
  %t27 = trunc i64 %t18 to i32
  %t29 = load {ptr, ptr}, ptr %image_s12255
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
  %t43 = sext i32 0 to i64
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sge i64 %t40, %t43
  %t46 = icmp sle i64 %t40, %t44
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L632, label %L631, !prof !1
L631:
  br label %L630  ; bound check
L632:
  %t48 = trunc i64 %t40 to i32
  %t49 = call i8 @sparrow__logs__room_for_s3234037880(ptr %this_s12253, i32 %t27, i32 %t48)
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L633, label %L634  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L633:
  ; [sparrow-logs.adb:325:10]
  ; CALL Put_Name
  ; apply Put_Name (procedure)
  %t52 = load {ptr, ptr}, ptr %name_s12254
  call void @sparrow__logs__put_name_s3813611209(ptr %this_s12253, {ptr, ptr} %t52)
  ; [sparrow-logs.adb:326:10]
  ; CALL Put
  ; apply Put (procedure)
  %t54 = getelementptr i8, ptr %this_s12253, i64 4  ; field
  %t56 = getelementptr i8, ptr %this_s12253, i64 4  ; field
  %t59 = getelementptr i8, ptr %this_s12253, i64 0  ; field
  %t60 = load i32, ptr %t59  ; .Capacity
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.61
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t60, ptr %a1.last.addr.62
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t65
  %t67 = getelementptr i8, ptr %this_s12253, i64 0
  %t68 = load i32, ptr %t67  ; instance discriminant
  %t69 = sext i32 %t68 to i64
  %t72 = add i64 0, 4
  %t75 = sext i64 1 to i128
  %t76 = sext i64 %t69 to i128
  %t77 = sub i128 %t76, %t75
  %t78 = add i128 %t77, 1
  %t79 = icmp sgt i128 %t75, %t76
  %t80 = select i1 %t79, i128 0, i128 %t78
  %t81 = trunc i128 %t80 to i64
  %t82 = mul i64 1, %t81
  %t83 = add i64 %t72, %t82
  %t84 = getelementptr i8, ptr %this_s12253, i64 %t83  ; placed field
  %t86 = load i32, ptr %t84
  store i32 %t86, ptr %t85  ; copy-in
  %t87 = load {ptr, ptr}, ptr %image_s12255
  call void @sparrow__logs__put_s4114229120(ptr %t65, ptr %t85, {ptr, ptr} %t87)
  %t88 = load i32, ptr %t85  ; copy-out
  %t91 = icmp sge i32 %t88, 0
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L636, label %L635, !prof !1
L635:
  br label %L630  ; bound check
L636:
  store i32 %t88, ptr %t84  ; OUT param copy-back
  br label %L627
L634:
  br label %L627
  ; -- END IF
L627:
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-logs.adb:330:4]
; ============================================================
define void @sparrow__logs__add_s3941665816(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %name_s12257 = alloca {ptr, ptr}
  %value_s12258 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L638, label %L637, !prof !1  ; stack extent probe
L637:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L638
L638:
  %this_s12256 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12257
  store i64 %p2, ptr %value_s12258
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:331:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12256, i64 0
  %t9 = load i32, ptr %t8  ; instance discriminant
  %t10 = sext i32 %t9 to i64
  %t13 = add i64 0, 4
  %t16 = sext i64 1 to i128
  %t17 = sext i64 %t10 to i128
  %t18 = sub i128 %t17, %t16
  %t19 = add i128 %t18, 1
  %t20 = icmp sgt i128 %t16, %t17
  %t21 = select i1 %t20, i128 0, i128 %t19
  %t22 = trunc i128 %t21 to i64
  %t23 = mul i64 1, %t22
  %t24 = add i64 %t13, %t23
  %t26 = add i64 %t24, 4
  %t28 = add i64 %t26, 1
  %t29 = getelementptr i8, ptr %this_s12256, i64 %t28  ; placed field
  %t30 = load i8, ptr %t29  ; .Active
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L640, label %L641  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L640:
  ; [sparrow-logs.adb:332:10]
  ; CALL Add_Number
  ; apply Add_Number (procedure)
  %t33 = load {ptr, ptr}, ptr %name_s12257
  ; apply Decimal_Image (function)
  %t34 = load i64, ptr %value_s12258
  %t35 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t34)
  call void @sparrow__logs__add_number_s4075418929(ptr %this_s12256, {ptr, ptr} %t33, {ptr, ptr} %t35)
  br label %L639
L641:
  br label %L639
  ; -- END IF
L639:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Milliseconds_Image
  ; [sparrow-logs.adb:336:4]
; ============================================================
define {ptr, ptr} @sparrow__logs__milliseconds_image_s3417966994(i64 %p0) {
entry:
  %value_s12259 = alloca i64
  %micro_s12260 = alloca i64
  %whole_s12261 = alloca {ptr, ptr}
  %part_s12262 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L643, label %L642, !prof !1  ; stack extent probe
L642:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L643
L643:
  store i64 %p0, ptr %value_s12259
  ; [sparrow-logs.adb:337:7]
  ; CONST Micro : i64
  ; apply Long (type conversion)
  %t5 = load i64, ptr %value_s12259
  %t6 = add i32 0, 1000000
  %t8 = sext i32 %t6 to i64
  %t9 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t5, i64 %t8)
  %t10 = extractvalue {i64, i1} %t9, 0
  %t11 = extractvalue {i64, i1} %t9, 1
  br i1 %t11, label %L644, label %L645, !prof !0
L644:
  br label %L646
L646:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L645:
  %t13 = sitofp i64 %t10 to double  ; fixed>double
  %t14 = fmul double %t13, 0x3EE4F8B588E368F1  ; scale by SMALL
  %t15 = call double @llvm.round.f64(double %t14)
  %t16 = fptosi double %t15 to i64  ; fixed>integer
  ; bound check omitted: the operands confine the value to Long
  store i64 %t16, ptr %micro_s12260
  ; [sparrow-logs.adb:338:7]
  ; CONST Whole : {ptr, ptr}
  ; apply Decimal_Image (function)
  %t17 = load i64, ptr %micro_s12260
  %t20 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t17)
  %t21 = extractvalue {i64, i1} %t20, 0
  %t22 = extractvalue {i64, i1} %t20, 1
  br i1 %t22, label %L647, label %L648, !prof !0
L647:
  br label %L646  ; arithmetic overflow
L648:
  %t23 = icmp slt i64 %t17, 0
  %t18 = select i1 %t23, i64 %t21, i64 %t17
  %t24 = add i32 0, 1000
  %t26 = sext i32 %t24 to i64
  %t25 = udiv i64 %t18, %t26
  %t27 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t25)
  store {ptr, ptr} %t27, ptr %whole_s12261  ; the object IS the result
  ; [sparrow-logs.adb:339:7]
  ; CONST Part : {ptr, ptr}
  ; apply Decimal_Image (function)
  %t28 = load i64, ptr %micro_s12260
  %t31 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t28)
  %t32 = extractvalue {i64, i1} %t31, 0
  %t33 = extractvalue {i64, i1} %t31, 1
  br i1 %t33, label %L649, label %L650, !prof !0
L649:
  br label %L646  ; arithmetic overflow
L650:
  %t34 = icmp slt i64 %t28, 0
  %t29 = select i1 %t34, i64 %t32, i64 %t28
  %t35 = add i32 0, 1000
  %t37 = sext i32 %t35 to i64
  %t36 = urem i64 %t29, %t37
  %t38 = icmp ne i64 %t36, 0
  %t39 = xor i64 %t36, %t37
  %t40 = icmp slt i64 %t39, 0
  %t41 = and i1 %t38, %t40
  %t42 = add i64 %t36, %t37
  %t43 = select i1 %t41, i64 %t42, i64 %t36
  %t44 = add i32 0, 1000
  %t46 = sext i32 %t44 to i64
  %t47 = add nsw i64 %t43, %t46  ; wrapping here is erroneous or impossible
  %t48 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t47)
  store {ptr, ptr} %t48, ptr %part_s12262  ; the object IS the result
  ; [sparrow-logs.adb:341:7]
  ; RETURN from Milliseconds_Image
  ; [sparrow-logs.adb:341:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t49 = load i64, ptr %micro_s12260
  %t50 = add i32 0, 0
  %t52 = sext i32 %t50 to i64
  %t51 = icmp slt i64 %t49, %t52
  %t53 = zext i1 %t51 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L652, label %L653  ; IF expression condition
L652:
  %t55 = getelementptr [1 x i8], ptr @.str23, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t55, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd35, 1
  br label %L654
L654:
  br label %L651
L653:
  %t58 = getelementptr [0 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd36, 1
  br label %L655
L655:
  br label %L651
L651:
  %t61 = phi {ptr, ptr} [ %fat, %L654 ], [ %fat.60, %L655 ]
  %t62 = load {ptr, ptr}, ptr %whole_s12261
  %t63 = getelementptr [1 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %t63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr @.bnd37, 1
  ; apply Part (symbol)
  %t66 = load {ptr, ptr}, ptr %part_s12262
  %a.data = extractvalue {ptr, ptr} %t66, 0
  %a.bounds = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t74 = load {ptr, ptr}, ptr %part_s12262
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %t78 = add i32 0, 1
  %t80 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.77, i32 %t78)
  %t81 = extractvalue {i32, i1} %t80, 0
  %t82 = extractvalue {i32, i1} %t80, 1
  br i1 %t82, label %L656, label %L657, !prof !0
L656:
  br label %L646  ; arithmetic overflow
L657:
  %t84 = load {ptr, ptr}, ptr %part_s12262
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = icmp slt i32 %t81, %a1.first
  %t89 = icmp sgt i32 %t81, %a1.last
  %t90 = or i1 %t88, %t89
  %t91 = icmp slt i32 %a1.last.87, %a1.first
  %t92 = or i1 %t90, %t91
  %t93 = icmp sgt i32 %a1.last.87, %a1.last
  %t94 = or i1 %t92, %t93
  %t95 = icmp sle i32 %t81, %a1.last.87
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L658, label %L659, !prof !0
L658:
  br label %L646  ; slice bound outside array
L659:
  %t97 = sub i32 %t81, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t97  ; &A (slice'FIRST)
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t81, ptr %a1.first.addr.100
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.87, ptr %a1.last.addr.101
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr %a.bounds.slot, 1
  %a.bounds.104 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %a.data.109 = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.110 = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  %a1.first.112 = load i32, ptr %a1.first.addr.111
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.114 = load i32, ptr %a1.last.addr.113
  %a.data.115 = extractvalue {ptr, ptr} %t62, 0
  %a.bounds.116 = extractvalue {ptr, ptr} %fat.65, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %a.data.121 = extractvalue {ptr, ptr} %fat.65, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %fat.103, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %a.data.127 = extractvalue {ptr, ptr} %fat.103, 0
  %t128 = sext i32 %a1.first.106 to i64
  %t129 = sext i32 %a1.last.108 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %t134 = sext i32 %a1.first.112 to i64
  %t135 = sext i32 %a1.last.114 to i64
  %t136 = sub i64 %t135, %t134
  %t137 = add i64 %t136, 1
  %t138 = icmp sgt i64 %t134, %t135
  %t139 = select i1 %t138, i64 0, i64 %t137
  %t140 = add i64 %t133, %t139
  %t141 = sext i32 %a1.first.118 to i64
  %t142 = sext i32 %a1.last.120 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = add i64 %t140, %t146
  %t148 = sext i32 %a1.first.124 to i64
  %t149 = sext i32 %a1.last.126 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t154 = add i64 %t147, %t153
  %t155 = icmp eq i64 %t133, 0
  %t156 = select i1 %t155, i32 %a1.first.112, i32 %a1.first.106  ; result low (null-left → right's low)
  %t157 = icmp eq i64 %t140, 0
  %t158 = select i1 %t157, i32 %a1.first.118, i32 %t156  ; result low (null-left → right's low)
  %t159 = icmp eq i64 %t147, 0
  %t160 = select i1 %t159, i32 %a1.first.124, i32 %t158  ; result low (null-left → right's low)
  %t161 = sext i32 %t160 to i64
  %t162 = add i64 %t161, %t154
  %t163 = sub i64 %t162, 1  ; low + total_len - 1
  %t164 = sext i32 %a1.last.126 to i64
  %t165 = select i1 %t159, i64 %t164, i64 %t163  ; result high (null-left → right's high)
  %t166 = icmp ne i64 %t154, 0
  %t168 = sext i32 2147483647 to i64
  %t169 = icmp sgt i64 %t165, %t168
  %t170 = and i1 %t169, %t166  ; upper-bound check (non-null result)
  br i1 %t170, label %L660, label %L661, !prof !0
L660:
  br label %L646  ; catenation result upper bound exceeds index subtype
L661:
  %a.block.bytes = add i64 %t154, 8  ; bounds and elements together
  %a.bounds.172 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.173 = getelementptr i8, ptr %a.bounds.172, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.173, ptr %a.data.109, i64 %t133, i1 false)
  %t174 = getelementptr i8, ptr %a.data.173, i64 %t133
  call void @llvm.memcpy.p0.p0.i64(ptr %t174, ptr %a.data.115, i64 %t139, i1 false)
  %t175 = add i64 %t133, %t139  ; past operand 2
  %t176 = getelementptr i8, ptr %a.data.173, i64 %t175
  call void @llvm.memcpy.p0.p0.i64(ptr %t176, ptr %a.data.121, i64 %t146, i1 false)
  %t177 = add i64 %t175, %t146  ; past operand 3
  %t178 = getelementptr i8, ptr %a.data.173, i64 %t177
  call void @llvm.memcpy.p0.p0.i64(ptr %t178, ptr %a.data.127, i64 %t153, i1 false)
  %t179 = trunc i64 %t165 to i32
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  store i32 %t160, ptr %a1.first.addr.180
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  store i32 %t179, ptr %a1.last.addr.181
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %a.data.173, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr %a.bounds.172, 1
  ret {ptr, ptr} %fat.183
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-logs.adb:344:4]
; ============================================================
define void @sparrow__logs__add_s3058316260(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %name_s12264 = alloca {ptr, ptr}
  %value_s12265 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L663, label %L662, !prof !1  ; stack extent probe
L662:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L663
L663:
  %this_s12263 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12264
  store i64 %p2, ptr %value_s12265
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:345:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12263, i64 0
  %t9 = load i32, ptr %t8  ; instance discriminant
  %t10 = sext i32 %t9 to i64
  %t13 = add i64 0, 4
  %t16 = sext i64 1 to i128
  %t17 = sext i64 %t10 to i128
  %t18 = sub i128 %t17, %t16
  %t19 = add i128 %t18, 1
  %t20 = icmp sgt i128 %t16, %t17
  %t21 = select i1 %t20, i128 0, i128 %t19
  %t22 = trunc i128 %t21 to i64
  %t23 = mul i64 1, %t22
  %t24 = add i64 %t13, %t23
  %t26 = add i64 %t24, 4
  %t28 = add i64 %t26, 1
  %t29 = getelementptr i8, ptr %this_s12263, i64 %t28  ; placed field
  %t30 = load i8, ptr %t29  ; .Active
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L665, label %L666  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L665:
  ; [sparrow-logs.adb:346:10]
  ; CALL Add_Number
  ; apply Add_Number (procedure)
  %t33 = load {ptr, ptr}, ptr %name_s12264
  ; apply Milliseconds_Image (function)
  %t34 = load i64, ptr %value_s12265
  %t35 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t36 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t37 = icmp sge i64 %t34, %t35
  %t38 = icmp sle i64 %t34, %t36
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L668, label %L667, !prof !1
L667:
  br label %L669
L669:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; bound check
  unreachable
L668:
  %t41 = call {ptr, ptr} @sparrow__logs__milliseconds_image_s3417966994(i64 %t34)
  call void @sparrow__logs__add_number_s4075418929(ptr %this_s12263, {ptr, ptr} %t33, {ptr, ptr} %t41)
  br label %L664
L666:
  br label %L664
  ; -- END IF
L664:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Write
  ; [sparrow-logs.adb:352:4]
; ============================================================
define void @sparrow__logs__write_s2980442583(ptr nonnull noalias %p0) {
entry:
  %target_s12268 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t99 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t119 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.193 = alloca [2 x i32]  ; bounds for 1 dims
  %t201 = alloca {ptr, ptr}  ; by-ref fat ptr for discriminated component
  %t221 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.244 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.290 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.326 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.372 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L671, label %L670, !prof !1  ; stack extent probe
L670:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L671
L671:
  %this_s12267 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-logs.adb:353:7]
  ; CONST Target : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__logs__sink_now
  store {ptr, ptr} %t5, ptr %target_s12268
  ; [sparrow-logs.adb:355:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %this_s12267, i64 0
  %t8 = load i32, ptr %t7  ; instance discriminant
  %t9 = sext i32 %t8 to i64
  %t12 = add i64 0, 4
  %t15 = sext i64 1 to i128
  %t16 = sext i64 %t9 to i128
  %t17 = sub i128 %t16, %t15
  %t18 = add i128 %t17, 1
  %t19 = icmp sgt i128 %t15, %t16
  %t20 = select i1 %t19, i128 0, i128 %t18
  %t21 = trunc i128 %t20 to i64
  %t22 = mul i64 1, %t21
  %t23 = add i64 %t12, %t22
  %t25 = add i64 %t23, 4
  %t27 = add i64 %t25, 1
  %t28 = getelementptr i8, ptr %this_s12267, i64 %t27  ; placed field
  %t29 = load i8, ptr %t28  ; .Active
  %t31 = icmp ne i8 %t29, 0
  %t32 = xor i1 %t31, 1
  %t30 = zext i1 %t32 to i8
  %t33 = icmp ne i8 %t30, 0
  br i1 %t33, label %L673, label %L674  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L673:
  ; [sparrow-logs.adb:356:10]
  ; RETURN from Write
  ret void
L674:
  br label %L672
  ; -- END IF
L672:
  ; [sparrow-logs.adb:358:7]
  ; ASSIGN .Active :=
  %t35 = getelementptr i8, ptr %this_s12267, i64 0
  %t36 = load i32, ptr %t35  ; instance discriminant
  %t37 = sext i32 %t36 to i64
  %t40 = add i64 0, 4
  %t43 = sext i64 1 to i128
  %t44 = sext i64 %t37 to i128
  %t45 = sub i128 %t44, %t43
  %t46 = add i128 %t45, 1
  %t47 = icmp sgt i128 %t43, %t44
  %t48 = select i1 %t47, i128 0, i128 %t46
  %t49 = trunc i128 %t48 to i64
  %t50 = mul i64 1, %t49
  %t51 = add i64 %t40, %t50
  %t53 = add i64 %t51, 4
  %t55 = add i64 %t53, 1
  %t56 = getelementptr i8, ptr %this_s12267, i64 %t55  ; placed field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t56  ; assignment
  ; [sparrow-logs.adb:359:7]
  ; IF statement
  ; -- evaluate condition
  %t59 = getelementptr i8, ptr %this_s12267, i64 0
  %t60 = load i32, ptr %t59  ; instance discriminant
  %t61 = sext i32 %t60 to i64
  %t64 = add i64 0, 4
  %t67 = sext i64 1 to i128
  %t68 = sext i64 %t61 to i128
  %t69 = sub i128 %t68, %t67
  %t70 = add i128 %t69, 1
  %t71 = icmp sgt i128 %t67, %t68
  %t72 = select i1 %t71, i128 0, i128 %t70
  %t73 = trunc i128 %t72 to i64
  %t74 = mul i64 1, %t73
  %t75 = add i64 %t64, %t74
  %t77 = add i64 %t75, 4
  %t79 = add i64 %t77, 1
  %t81 = add i64 %t79, 1
  %t83 = add i64 %t81, 1
  %t84 = getelementptr i8, ptr %this_s12267, i64 %t83  ; placed field
  %t85 = load i8, ptr %t84  ; .Truncated
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L676, label %L677  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L676:
  ; [sparrow-logs.adb:360:10]
  ; CALL Put
  ; apply Put (procedure)
  %t88 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t90 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t93 = getelementptr i8, ptr %this_s12267, i64 0  ; field
  %t94 = load i32, ptr %t93  ; .Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t94, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t99
  %t101 = getelementptr i8, ptr %this_s12267, i64 0
  %t102 = load i32, ptr %t101  ; instance discriminant
  %t103 = sext i32 %t102 to i64
  %t106 = add i64 0, 4
  %t109 = sext i64 1 to i128
  %t110 = sext i64 %t103 to i128
  %t111 = sub i128 %t110, %t109
  %t112 = add i128 %t111, 1
  %t113 = icmp sgt i128 %t109, %t110
  %t114 = select i1 %t113, i128 0, i128 %t112
  %t115 = trunc i128 %t114 to i64
  %t116 = mul i64 1, %t115
  %t117 = add i64 %t106, %t116
  %t118 = getelementptr i8, ptr %this_s12267, i64 %t117  ; placed field
  %t120 = load i32, ptr %t118
  store i32 %t120, ptr %t119  ; copy-in
  ; [sparrow-logs.adb:360:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t122 = getelementptr i8, ptr %this_s12267, i64 0
  %t123 = load i32, ptr %t122  ; instance discriminant
  %t124 = sext i32 %t123 to i64
  %t127 = add i64 0, 4
  %t130 = sext i64 1 to i128
  %t131 = sext i64 %t124 to i128
  %t132 = sub i128 %t131, %t130
  %t133 = add i128 %t132, 1
  %t134 = icmp sgt i128 %t130, %t131
  %t135 = select i1 %t134, i128 0, i128 %t133
  %t136 = trunc i128 %t135 to i64
  %t137 = mul i64 1, %t136
  %t138 = add i64 %t127, %t137
  %t140 = add i64 %t138, 4
  %t142 = add i64 %t140, 1
  %t144 = add i64 %t142, 1
  %t145 = getelementptr i8, ptr %this_s12267, i64 %t144  ; placed field
  %t146 = load i8, ptr %t145  ; .As_Json
  %t147 = icmp ne i8 %t146, 0
  br i1 %t147, label %L679, label %L680  ; IF expression condition
L679:
  %t148 = getelementptr [17 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.149 = insertvalue {ptr, ptr} undef, ptr %t148, 0
  %fat.150 = insertvalue {ptr, ptr} %fat.data.149, ptr @.bnd38, 1
  br label %L681
L681:
  br label %L678
L680:
  %t151 = getelementptr [15 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd39, 1
  br label %L682
L682:
  br label %L678
L678:
  %t154 = phi {ptr, ptr} [ %fat.150, %L681 ], [ %fat.153, %L682 ]
  call void @sparrow__logs__put_s4114229120(ptr %t99, ptr %t119, {ptr, ptr} %t154)
  %t155 = load i32, ptr %t119  ; copy-out
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L684, label %L683, !prof !1
L683:
  br label %L685
L685:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t161)  ; bound check
  unreachable
L684:
  store i32 %t155, ptr %t118  ; OUT param copy-back
  br label %L675
L677:
  br label %L675
  ; -- END IF
L675:
  ; [sparrow-logs.adb:362:7]
  ; IF statement
  ; -- evaluate condition
  %t163 = getelementptr i8, ptr %this_s12267, i64 0
  %t164 = load i32, ptr %t163  ; instance discriminant
  %t165 = sext i32 %t164 to i64
  %t168 = add i64 0, 4
  %t171 = sext i64 1 to i128
  %t172 = sext i64 %t165 to i128
  %t173 = sub i128 %t172, %t171
  %t174 = add i128 %t173, 1
  %t175 = icmp sgt i128 %t171, %t172
  %t176 = select i1 %t175, i128 0, i128 %t174
  %t177 = trunc i128 %t176 to i64
  %t178 = mul i64 1, %t177
  %t179 = add i64 %t168, %t178
  %t181 = add i64 %t179, 4
  %t183 = add i64 %t181, 1
  %t185 = add i64 %t183, 1
  %t186 = getelementptr i8, ptr %this_s12267, i64 %t185  ; placed field
  %t187 = load i8, ptr %t186  ; .As_Json
  %t188 = icmp ne i8 %t187, 0
  br i1 %t188, label %L687, label %L688  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L687:
  ; [sparrow-logs.adb:363:10]
  ; CALL Put
  ; apply Put (procedure)
  %t190 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t192 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t195 = getelementptr i8, ptr %this_s12267, i64 0  ; field
  %t196 = load i32, ptr %t195  ; .Capacity
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.slot.193, i32 0
  store i32 1, ptr %a1.first.addr.197
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.slot.193, i32 1
  store i32 %t196, ptr %a1.last.addr.198
  %fat.data.199 = insertvalue {ptr, ptr} undef, ptr %t192, 0
  %fat.200 = insertvalue {ptr, ptr} %fat.data.199, ptr %a.bounds.slot.193, 1
  store {ptr, ptr} %fat.200, ptr %t201
  %t203 = getelementptr i8, ptr %this_s12267, i64 0
  %t204 = load i32, ptr %t203  ; instance discriminant
  %t205 = sext i32 %t204 to i64
  %t208 = add i64 0, 4
  %t211 = sext i64 1 to i128
  %t212 = sext i64 %t205 to i128
  %t213 = sub i128 %t212, %t211
  %t214 = add i128 %t213, 1
  %t215 = icmp sgt i128 %t211, %t212
  %t216 = select i1 %t215, i128 0, i128 %t214
  %t217 = trunc i128 %t216 to i64
  %t218 = mul i64 1, %t217
  %t219 = add i64 %t208, %t218
  %t220 = getelementptr i8, ptr %this_s12267, i64 %t219  ; placed field
  %t222 = load i32, ptr %t220
  store i32 %t222, ptr %t221  ; copy-in
  %t223 = add i8 0, 125
  %t226 = zext i8 %t223 to i32
  %t227 = icmp sge i32 %t226, 0
  %t228 = icmp sle i32 %t226, 255
  %t229 = and i1 %t227, %t228
  br i1 %t229, label %L690, label %L689, !prof !1
L689:
  br label %L685  ; bound check
L690:
  call void @sparrow__logs__put_s2933835437(ptr %t201, ptr %t221, i8 %t223)
  %t230 = load i32, ptr %t221  ; copy-out
  %t233 = icmp sge i32 %t230, 0
  %t234 = icmp sle i32 %t230, 2147483647
  %t235 = and i1 %t233, %t234
  br i1 %t235, label %L692, label %L691, !prof !1
L691:
  br label %L685  ; bound check
L692:
  store i32 %t230, ptr %t220  ; OUT param copy-back
  br label %L686
L688:
  br label %L686
  ; -- END IF
L686:
  ; [sparrow-logs.adb:365:7]
  ; IF statement
  ; -- evaluate condition
  %t236 = load {ptr, ptr}, ptr %target_s12268
  %t237 = inttoptr i64 0 to ptr
  %t239 = extractvalue {ptr, ptr} %t236, 0
  %t238 = icmp eq ptr %t239, %t237
  %t240 = zext i1 %t238 to i8
  %t241 = icmp ne i8 %t240, 0
  br i1 %t241, label %L694, label %L695  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L694:
  ; [sparrow-logs.adb:366:10]
  ; CALL Write_Out
  ; apply Write_Out (procedure)
  %t243 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t246 = getelementptr i8, ptr %this_s12267, i64 0  ; field
  %t247 = load i32, ptr %t246  ; .Capacity
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 0
  store i32 1, ptr %a1.first.addr.248
  %a1.last.addr.249 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 1
  store i32 %t247, ptr %a1.last.addr.249
  %fat.data.250 = insertvalue {ptr, ptr} undef, ptr %t243, 0
  %fat.251 = insertvalue {ptr, ptr} %fat.data.250, ptr %a.bounds.slot.244, 1
  %a.data = extractvalue {ptr, ptr} %fat.251, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.251, 1
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.254
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.256
  %t258 = add i32 0, 1
  %t260 = getelementptr i8, ptr %this_s12267, i64 0
  %t261 = load i32, ptr %t260  ; instance discriminant
  %t262 = sext i32 %t261 to i64
  %t265 = add i64 0, 4
  %t268 = sext i64 1 to i128
  %t269 = sext i64 %t262 to i128
  %t270 = sub i128 %t269, %t268
  %t271 = add i128 %t270, 1
  %t272 = icmp sgt i128 %t268, %t269
  %t273 = select i1 %t272, i128 0, i128 %t271
  %t274 = trunc i128 %t273 to i64
  %t275 = mul i64 1, %t274
  %t276 = add i64 %t265, %t275
  %t277 = getelementptr i8, ptr %this_s12267, i64 %t276  ; placed field
  %t278 = load i32, ptr %t277  ; .Last
  %t279 = icmp slt i32 %t258, %a1.first
  %t280 = icmp sgt i32 %t258, %a1.last
  %t281 = or i1 %t279, %t280
  %t282 = icmp slt i32 %t278, %a1.first
  %t283 = or i1 %t281, %t282
  %t284 = icmp sgt i32 %t278, %a1.last
  %t285 = or i1 %t283, %t284
  %t286 = icmp sle i32 %t258, %t278
  %t287 = and i1 %t285, %t286
  br i1 %t287, label %L696, label %L697, !prof !0
L696:
  br label %L685  ; slice bound outside array
L697:
  %t288 = sub i32 %t258, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t288  ; &A (slice'FIRST)
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.slot.290, i32 0
  store i32 %t258, ptr %a1.first.addr.291
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.slot.290, i32 1
  store i32 %t278, ptr %a1.last.addr.292
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr %a.bounds.slot.290, 1
  %t296 = getelementptr i8, ptr %this_s12267, i64 0
  %t297 = load i32, ptr %t296  ; instance discriminant
  %t298 = sext i32 %t297 to i64
  %t301 = add i64 0, 4
  %t304 = sext i64 1 to i128
  %t305 = sext i64 %t298 to i128
  %t306 = sub i128 %t305, %t304
  %t307 = add i128 %t306, 1
  %t308 = icmp sgt i128 %t304, %t305
  %t309 = select i1 %t308, i128 0, i128 %t307
  %t310 = trunc i128 %t309 to i64
  %t311 = mul i64 1, %t310
  %t312 = add i64 %t301, %t311
  %t314 = add i64 %t312, 4
  %t315 = getelementptr i8, ptr %this_s12267, i64 %t314  ; placed field
  %t316 = load i8, ptr %t315  ; .At_Level
  %t318 = icmp sge i8 %t316, 2
  %t319 = zext i1 %t318 to i8
  call void @sparrow__logs__write_out_s3462114318({ptr, ptr} %fat.294, i8 %t319)
  br label %L693
L695:
  ; -- ELSE branch
  ; [sparrow-logs.adb:368:10]
  ; apply Target (symbol)
  %t320 = load {ptr, ptr}, ptr %target_s12268
  %a.data.321 = extractvalue {ptr, ptr} %t320, 0
  %a.bounds.322 = extractvalue {ptr, ptr} %t320, 1
  %t323 = icmp eq ptr %a.data.321, null
  br i1 %t323, label %L698, label %L699, !prof !0
L698:
  br label %L685  ; access check (null dereference)
L699:
  %t325 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t328 = getelementptr i8, ptr %this_s12267, i64 0  ; field
  %t329 = load i32, ptr %t328  ; .Capacity
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.slot.326, i32 0
  store i32 1, ptr %a1.first.addr.330
  %a1.last.addr.331 = getelementptr inbounds i32, ptr %a.bounds.slot.326, i32 1
  store i32 %t329, ptr %a1.last.addr.331
  %fat.data.332 = insertvalue {ptr, ptr} undef, ptr %t325, 0
  %fat.333 = insertvalue {ptr, ptr} %fat.data.332, ptr %a.bounds.slot.326, 1
  %a.data.334 = extractvalue {ptr, ptr} %fat.333, 0
  %a.bounds.335 = extractvalue {ptr, ptr} %fat.333, 1
  %a1.first.addr.336 = getelementptr inbounds i32, ptr %a.bounds.335, i32 0
  %a1.first.337 = load i32, ptr %a1.first.addr.336
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.335, i32 1
  %a1.last.339 = load i32, ptr %a1.last.addr.338
  %t340 = add i32 0, 1
  %t342 = getelementptr i8, ptr %this_s12267, i64 0
  %t343 = load i32, ptr %t342  ; instance discriminant
  %t344 = sext i32 %t343 to i64
  %t347 = add i64 0, 4
  %t350 = sext i64 1 to i128
  %t351 = sext i64 %t344 to i128
  %t352 = sub i128 %t351, %t350
  %t353 = add i128 %t352, 1
  %t354 = icmp sgt i128 %t350, %t351
  %t355 = select i1 %t354, i128 0, i128 %t353
  %t356 = trunc i128 %t355 to i64
  %t357 = mul i64 1, %t356
  %t358 = add i64 %t347, %t357
  %t359 = getelementptr i8, ptr %this_s12267, i64 %t358  ; placed field
  %t360 = load i32, ptr %t359  ; .Last
  %t361 = icmp slt i32 %t340, %a1.first.337
  %t362 = icmp sgt i32 %t340, %a1.last.339
  %t363 = or i1 %t361, %t362
  %t364 = icmp slt i32 %t360, %a1.first.337
  %t365 = or i1 %t363, %t364
  %t366 = icmp sgt i32 %t360, %a1.last.339
  %t367 = or i1 %t365, %t366
  %t368 = icmp sle i32 %t340, %t360
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L700, label %L701, !prof !0
L700:
  br label %L685  ; slice bound outside array
L701:
  %t370 = sub i32 %t340, %a1.first.337
  %slice.data.371 = getelementptr inbounds [1 x i8], ptr %a.data.334, i32 %t370  ; &A (slice'FIRST)
  %a1.first.addr.373 = getelementptr inbounds i32, ptr %a.bounds.slot.372, i32 0
  store i32 %t340, ptr %a1.first.addr.373
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.slot.372, i32 1
  store i32 %t360, ptr %a1.last.addr.374
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %slice.data.371, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr %a.bounds.slot.372, 1
  call void %a.data.321(ptr %a.bounds.322, {ptr, ptr} %fat.376)
  br label %L693
  ; -- END IF
L693:
  ret void
}


; ============================================================
; PROCEDURE Write_Out
  ; [sparrow-logs.adb:375:4]
; ============================================================
define void @sparrow__logs__write_out_s3462114318({ptr, ptr} %p0, i8 %p1) {
entry:
  %line_s12269 = alloca {ptr, ptr}
  %urgent_s12270 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L703, label %L702, !prof !1  ; stack extent probe
L702:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L703
L703:
  store {ptr, ptr} %p0, ptr %line_s12269
  store i8 %p1, ptr %urgent_s12270
  ; [sparrow-logs.adb:376:7]
  ; CALL Log
  ; apply Log (procedure)
  %t5 = load {ptr, ptr}, ptr %line_s12269
  call void @sparrow__io__process__log_s2428157781({ptr, ptr} %t5)
  ret void
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-logs.adb:379:4]
; ============================================================
define void @sparrow__logs__flush_s3825267641() inlinehint nounwind uwtable {
entry:
  ret void
}


; ============================================================
; PROCEDURE Configure_Output
  ; [sparrow-logs.adb:381:4]
; ============================================================
define void @sparrow__logs__configure_output_s2632593752(i8 %p0, i64 %p1, i8 %p2) inlinehint nounwind uwtable {
entry:
  %buffered_s12271 = alloca i8
  %flush_interval_s12272 = alloca i64
  %on_overflow_s12273 = alloca i8
  store i8 %p0, ptr %buffered_s12271
  store i64 %p1, ptr %flush_interval_s12272
  store i8 %p2, ptr %on_overflow_s12273
  ret void
}


; ============================================================
; PROCEDURE Log
  ; [sparrow-logs.adb:389:4]
; ============================================================
define void @sparrow__logs__log_s2918265702(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %at_level_s12274 = alloca i8
  %message_s12275 = alloca {ptr, ptr}
  %details_s12276 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %target_s12277 = alloca {ptr, ptr}
  %room_s12278 = alloca i32
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %line_s12279 = alloca {ptr, ptr}
  %line_s12280 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12281 = alloca i32
  %t87 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.118 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L709, label %L708, !prof !1  ; stack extent probe
L708:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L709
L709:
  store i8 %p0, ptr %at_level_s12274
  store {ptr, ptr} %p1, ptr %message_s12275
  store {ptr, ptr} %p2, ptr %details_s12276
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:390:7]
  ; CONST Target : {ptr, ptr}
  %t7 = load {ptr, ptr}, ptr @sparrow__logs__sink_now
  store {ptr, ptr} %t7, ptr %target_s12277
  ; [sparrow-logs.adb:391:7]
  ; CONST Room : i32
  ; apply Worst_Length (function)
  %t8 = load {ptr, ptr}, ptr %message_s12275
  %t9 = load {ptr, ptr}, ptr %details_s12276
  %t10 = call i32 @sparrow__logs__worst_length_s4005523293({ptr, ptr} %t8, {ptr, ptr} %t9)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t10, ptr %room_s12278
  ; [sparrow-logs.adb:393:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i8, ptr %at_level_s12274, !range !8
  %t12 = load atomic volatile i8, ptr @sparrow__logs__threshold_now seq_cst, align 1
  %t13 = icmp slt i8 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L711, label %L712  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L711:
  ; [sparrow-logs.adb:394:10]
  ; RETURN from Log
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-logs.adb:395:7]
L712:
  %t17 = load {ptr, ptr}, ptr %target_s12277
  %t18 = inttoptr i64 0 to ptr
  %t20 = extractvalue {ptr, ptr} %t17, 0
  %t19 = icmp ne ptr %t20, %t18
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check715
Lorelse_check715:
  br i1 %t22, label %Lorelse_done714, label %Lorelse_right713
Lorelse_right713:
  %t23 = load i32, ptr %room_s12278, !range !10
  %t24 = add i32 0, 16384
  %t25 = icmp sgt i32 %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_merge716
Lorelse_merge716:
  br label %Lorelse_done714
Lorelse_done714:
  %t28 = phi i1 [ true, %Lorelse_check715 ], [ %t27, %Lorelse_merge716 ]
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L717, label %L718  ; ELSIF cond
L717:
  ; [sparrow-logs.adb:396:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.32 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.32, ptr %ss.mark.31
  ; [sparrow-logs.adb:397:13]
  ; CONST Line : {ptr, ptr}
  ; apply Format_Line (function)
  %t33 = load i8, ptr %at_level_s12274, !range !8
  %t34 = load {ptr, ptr}, ptr %message_s12275
  %t35 = load {ptr, ptr}, ptr %details_s12276
  %t36 = call {ptr, ptr} @sparrow__logs__format_line_s4274324660(i8 %t33, {ptr, ptr} %t34, {ptr, ptr} %t35)
  store {ptr, ptr} %t36, ptr %line_s12279  ; the object IS the result
  ; [sparrow-logs.adb:399:13]
  ; IF statement
  ; -- evaluate condition
  %t37 = load {ptr, ptr}, ptr %target_s12277
  %t38 = inttoptr i64 0 to ptr
  %t40 = extractvalue {ptr, ptr} %t37, 0
  %t39 = icmp eq ptr %t40, %t38
  %t41 = zext i1 %t39 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L720, label %L721  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L720:
  ; [sparrow-logs.adb:400:16]
  ; CALL Write_Out
  ; apply Write_Out (procedure)
  %t43 = load {ptr, ptr}, ptr %line_s12279
  %t44 = load i8, ptr %at_level_s12274, !range !8
  %t46 = icmp sge i8 %t44, 2
  %t47 = zext i1 %t46 to i8
  call void @sparrow__logs__write_out_s3462114318({ptr, ptr} %t43, i8 %t47)
  br label %L719
L721:
  ; -- ELSE branch
  ; [sparrow-logs.adb:402:16]
  ; apply Target (symbol)
  %t48 = load {ptr, ptr}, ptr %target_s12277
  %a.data = extractvalue {ptr, ptr} %t48, 0
  %a.bounds = extractvalue {ptr, ptr} %t48, 1
  %t51 = icmp eq ptr %a.data, null
  br i1 %t51, label %L722, label %L723, !prof !0
L722:
  br label %L724
L724:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t52)  ; access check (null dereference)
  unreachable
L723:
  %t53 = load {ptr, ptr}, ptr %line_s12279
  call void %a.data(ptr %a.bounds, {ptr, ptr} %t53)
  br label %L719
  ; -- END IF
L719:
  %ss.mark.held.54 = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.54)  ; secondary stack master left
  br label %L710
L718:
  ; -- ELSE branch
  ; [sparrow-logs.adb:406:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-logs.adb:407:13]
  ; VAR Line : {ptr, ptr}
  %t55 = load i32, ptr %room_s12278, !range !10
  %t59 = icmp slt i32 1, 1
  %t60 = icmp sgt i32 %t55, 2147483647
  %t61 = or i1 %t59, %t60
  %t62 = icmp sle i32 1, %t55
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L725, label %L726, !prof !0
L725:
  br label %L724  ; index range not compatible with index subtype
L726:
  %t65 = sext i32 1 to i64
  %t66 = sext i32 %t55 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = mul i64 %t70, 1
  %t72 = icmp ugt i64 %t71, 2147483647
  br i1 %t72, label %L727, label %L728, !prof !0
L727:
  br label %L729
L729:
  %t73 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t73)  ; array object size exceeds INTEGER range
  unreachable
L728:
  %stack.now.74 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.75 = ptrtoint ptr %stack.now.74 to i64
  %frame.reaches = sub i64 %stack.now.addr.75, %t71  ; where this frame reaches
  %stack.floor.77 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.78 = icmp ugt i64 %frame.reaches, %stack.floor.77
  br i1 %stack.fits.78, label %L731, label %L730, !prof !1  ; stack extent probe
L730:
  call void @__ada_stack_check(i64 %t71)  ; storage exhaustion check
  br label %L731
L731:
  %t79 = alloca i8, i64 %t71, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t79)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t55, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %line_s12280
  ; [sparrow-logs.adb:408:13]
  ; VAR Last : i32
  ; [sparrow-logs.adb:410:13]
  ; CALL Format_Into
  ; apply Format_Into (procedure)
  %t88 = load i32, ptr %last_s12281
  store i32 %t88, ptr %t87  ; copy-in
  %t89 = load i8, ptr %at_level_s12274, !range !8
  %t90 = load {ptr, ptr}, ptr %message_s12275
  %t91 = load {ptr, ptr}, ptr %details_s12276
  call void @sparrow__logs__format_into_s4290586569(ptr %line_s12280, ptr %t87, i8 %t89, {ptr, ptr} %t90, {ptr, ptr} %t91)
  %t92 = load i32, ptr %t87  ; copy-out
  %t95 = icmp sge i32 %t92, 0
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L733, label %L732, !prof !1
L732:
  br label %L724  ; bound check
L733:
  store i32 %t92, ptr %last_s12281  ; OUT param copy-back
  ; [sparrow-logs.adb:411:13]
  ; CALL Write_Out
  ; apply Write_Out (procedure)
  ; apply Line (symbol)
  %t98 = load {ptr, ptr}, ptr %line_s12280
  %a.data.99 = extractvalue {ptr, ptr} %t98, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last = load i32, ptr %a1.last.addr.103
  %t105 = add i32 0, 1
  %t106 = load i32, ptr %last_s12281
  %t107 = icmp slt i32 %t105, %a1.first
  %t108 = icmp sgt i32 %t105, %a1.last
  %t109 = or i1 %t107, %t108
  %t110 = icmp slt i32 %t106, %a1.first
  %t111 = or i1 %t109, %t110
  %t112 = icmp sgt i32 %t106, %a1.last
  %t113 = or i1 %t111, %t112
  %t114 = icmp sle i32 %t105, %t106
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L734, label %L735, !prof !0
L734:
  br label %L724  ; slice bound outside array
L735:
  %t116 = sub i32 %t105, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.99, i32 %t116  ; &A (slice'FIRST)
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 0
  store i32 %t105, ptr %a1.first.addr.119
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 1
  store i32 %t106, ptr %a1.last.addr.120
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr %a.bounds.slot.118, 1
  %t123 = load i8, ptr %at_level_s12274, !range !8
  %t125 = icmp sge i8 %t123, 2
  %t126 = zext i1 %t125 to i8
  call void @sparrow__logs__write_out_s3462114318({ptr, ptr} %fat.122, i8 %t126)
  br label %L710
  ; -- END IF
L710:
  %ss.mark.held.127 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.127)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Debug
  ; [sparrow-logs.adb:416:4]
; ============================================================
define void @sparrow__logs__debug_s3689801159({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6) {
entry:
  %message_s12282 = alloca {ptr, ptr}
  %first_s12283 = alloca {ptr, ptr}
  %second_s12284 = alloca {ptr, ptr}
  %third_s12285 = alloca {ptr, ptr}
  %fourth_s12286 = alloca {ptr, ptr}
  %fifth_s12287 = alloca {ptr, ptr}
  %sixth_s12288 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L737, label %L736, !prof !1  ; stack extent probe
L736:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L737
L737:
  store {ptr, ptr} %p0, ptr %message_s12282
  store {ptr, ptr} %p1, ptr %first_s12283
  store {ptr, ptr} %p2, ptr %second_s12284
  store {ptr, ptr} %p3, ptr %third_s12285
  store {ptr, ptr} %p4, ptr %fourth_s12286
  store {ptr, ptr} %p5, ptr %fifth_s12287
  store {ptr, ptr} %p6, ptr %sixth_s12288
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:417:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 0)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L739, label %L740  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L739:
  ; [sparrow-logs.adb:418:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12282
  %t12 = load {ptr, ptr}, ptr %first_s12283
  %t13 = load {ptr, ptr}, ptr %second_s12284
  %t14 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t12, {ptr, ptr} %t13)
  %t15 = load {ptr, ptr}, ptr %third_s12285
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %fourth_s12286
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %fifth_s12287
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %sixth_s12288
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  call void @sparrow__logs__log_s2918265702(i8 0, {ptr, ptr} %t11, {ptr, ptr} %t22)
  br label %L738
L740:
  br label %L738
  ; -- END IF
L738:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Info
  ; [sparrow-logs.adb:422:4]
; ============================================================
define void @sparrow__logs__info_s3689801159({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6) {
entry:
  %message_s12289 = alloca {ptr, ptr}
  %first_s12290 = alloca {ptr, ptr}
  %second_s12291 = alloca {ptr, ptr}
  %third_s12292 = alloca {ptr, ptr}
  %fourth_s12293 = alloca {ptr, ptr}
  %fifth_s12294 = alloca {ptr, ptr}
  %sixth_s12295 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L742, label %L741, !prof !1  ; stack extent probe
L741:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L742
L742:
  store {ptr, ptr} %p0, ptr %message_s12289
  store {ptr, ptr} %p1, ptr %first_s12290
  store {ptr, ptr} %p2, ptr %second_s12291
  store {ptr, ptr} %p3, ptr %third_s12292
  store {ptr, ptr} %p4, ptr %fourth_s12293
  store {ptr, ptr} %p5, ptr %fifth_s12294
  store {ptr, ptr} %p6, ptr %sixth_s12295
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:423:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 1)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L744, label %L745  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L744:
  ; [sparrow-logs.adb:424:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12289
  %t12 = load {ptr, ptr}, ptr %first_s12290
  %t13 = load {ptr, ptr}, ptr %second_s12291
  %t14 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t12, {ptr, ptr} %t13)
  %t15 = load {ptr, ptr}, ptr %third_s12292
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %fourth_s12293
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %fifth_s12294
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %sixth_s12295
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  call void @sparrow__logs__log_s2918265702(i8 1, {ptr, ptr} %t11, {ptr, ptr} %t22)
  br label %L743
L745:
  br label %L743
  ; -- END IF
L743:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Warning
  ; [sparrow-logs.adb:428:4]
; ============================================================
define void @sparrow__logs__warning_s3689801159({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6) {
entry:
  %message_s12296 = alloca {ptr, ptr}
  %first_s12297 = alloca {ptr, ptr}
  %second_s12298 = alloca {ptr, ptr}
  %third_s12299 = alloca {ptr, ptr}
  %fourth_s12300 = alloca {ptr, ptr}
  %fifth_s12301 = alloca {ptr, ptr}
  %sixth_s12302 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L747, label %L746, !prof !1  ; stack extent probe
L746:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L747
L747:
  store {ptr, ptr} %p0, ptr %message_s12296
  store {ptr, ptr} %p1, ptr %first_s12297
  store {ptr, ptr} %p2, ptr %second_s12298
  store {ptr, ptr} %p3, ptr %third_s12299
  store {ptr, ptr} %p4, ptr %fourth_s12300
  store {ptr, ptr} %p5, ptr %fifth_s12301
  store {ptr, ptr} %p6, ptr %sixth_s12302
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:429:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 2)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L749, label %L750  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L749:
  ; [sparrow-logs.adb:430:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12296
  %t12 = load {ptr, ptr}, ptr %first_s12297
  %t13 = load {ptr, ptr}, ptr %second_s12298
  %t14 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t12, {ptr, ptr} %t13)
  %t15 = load {ptr, ptr}, ptr %third_s12299
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %fourth_s12300
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %fifth_s12301
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %sixth_s12302
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  call void @sparrow__logs__log_s2918265702(i8 2, {ptr, ptr} %t11, {ptr, ptr} %t22)
  br label %L748
L750:
  br label %L748
  ; -- END IF
L748:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Error
  ; [sparrow-logs.adb:434:4]
; ============================================================
define void @sparrow__logs__error_s3689801159({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6) {
entry:
  %message_s12303 = alloca {ptr, ptr}
  %first_s12304 = alloca {ptr, ptr}
  %second_s12305 = alloca {ptr, ptr}
  %third_s12306 = alloca {ptr, ptr}
  %fourth_s12307 = alloca {ptr, ptr}
  %fifth_s12308 = alloca {ptr, ptr}
  %sixth_s12309 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L752, label %L751, !prof !1  ; stack extent probe
L751:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L752
L752:
  store {ptr, ptr} %p0, ptr %message_s12303
  store {ptr, ptr} %p1, ptr %first_s12304
  store {ptr, ptr} %p2, ptr %second_s12305
  store {ptr, ptr} %p3, ptr %third_s12306
  store {ptr, ptr} %p4, ptr %fourth_s12307
  store {ptr, ptr} %p5, ptr %fifth_s12308
  store {ptr, ptr} %p6, ptr %sixth_s12309
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:435:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 3)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L754, label %L755  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L754:
  ; [sparrow-logs.adb:436:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12303
  %t12 = load {ptr, ptr}, ptr %first_s12304
  %t13 = load {ptr, ptr}, ptr %second_s12305
  %t14 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t12, {ptr, ptr} %t13)
  %t15 = load {ptr, ptr}, ptr %third_s12306
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %fourth_s12307
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %fifth_s12308
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %sixth_s12309
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  call void @sparrow__logs__log_s2918265702(i8 3, {ptr, ptr} %t11, {ptr, ptr} %t22)
  br label %L753
L755:
  br label %L753
  ; -- END IF
L753:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__logs___elab() {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %sparrow__logs__wanted_level_s12371 = alloca {ptr, ptr}
  %sparrow__logs__wanted_format_s12372 = alloca {ptr, ptr}
  %t162 = alloca i1  ; whether the elements agree
  %t171 = alloca i1  ; membership choices
  %t203 = alloca i1  ; whether the elements agree
  %t243 = alloca i1  ; whether the elements agree
  %t288 = alloca i1  ; whether the elements agree
  %t331 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L757, label %L756, !prof !1  ; stack extent probe
L756:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L757
L757:
  ; elaborate Field_Start
  %t6 = add i32 0, 1
  %t7 = icmp slt i32 %t6, 0
  br i1 %t7, label %L760, label %L758, !prof !0
L758:
  %t8 = icmp sgt i32 %t6, 255
  br i1 %t8, label %L760, label %L759, !prof !0
L760:
  br label %L761
L761:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; 'VAL
  unreachable
L759:
  %t10 = trunc i32 %t6 to i8
  store i8 %t10, ptr @sparrow__logs__field_start
  ; elaborate Field_Middle
  %t12 = add i32 0, 2
  %t13 = icmp slt i32 %t12, 0
  br i1 %t13, label %L764, label %L762, !prof !0
L762:
  %t14 = icmp sgt i32 %t12, 255
  br i1 %t14, label %L764, label %L763, !prof !0
L764:
  br label %L761  ; 'VAL
L763:
  %t15 = trunc i32 %t12 to i8
  store i8 %t15, ptr @sparrow__logs__field_middle
  ; elaborate Threshold_Now
  store i8 1, ptr @sparrow__logs__threshold_now
  ; elaborate Style_Now
  store i8 0, ptr @sparrow__logs__style_now
  ; elaborate Sink_Now
  %t18 = inttoptr i64 0 to ptr
  %t20 = icmp eq ptr %t18, null
  br i1 %t20, label %L766, label %L765
L765:
  %t21 = load {ptr, ptr}, ptr %t18
  br label %L767
L766:
  br label %L767
L767:
  %t19 = phi {ptr, ptr} [ %t21, %L765 ], [ zeroinitializer, %L766 ]
  store {ptr, ptr} %t19, ptr @sparrow__logs__sink_now
  store i1 true, ptr @sparrow__logs___26_s4088468338.elab  ; & body elaborated
  store i1 true, ptr @sparrow__logs__field_s3890918758.elab  ; Field body elaborated
  store i1 true, ptr @sparrow__logs__field_s3720745613.elab  ; Field body elaborated
  store i1 true, ptr @sparrow__logs__field_s3738088511.elab  ; Field body elaborated
  store i1 true, ptr @sparrow__logs__field_s4142691905.elab  ; Field body elaborated
  store i1 true, ptr @sparrow__logs__enabled_s2965963150.elab  ; Enabled body elaborated
  store i1 true, ptr @sparrow__logs__configure_s2561426150.elab  ; Configure body elaborated
  store i1 true, ptr @sparrow__logs__set_sink_s3361721162.elab  ; Set_Sink body elaborated
  ; elaborate Level_Columns
  %t23 = getelementptr i8, ptr @sparrow__logs__level_columns, i64 0
  %t24 = getelementptr [8 x i8], ptr @.str28, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd40, 1
  %t31 = icmp sle i32 1, 8
  %t32 = icmp slt i32 1, 1
  %t33 = icmp sgt i32 8, 2147483647
  %t34 = or i1 %t32, %t33  ; component bounds vs index subtype
  %t35 = and i1 %t31, %t34
  br i1 %t35, label %L768, label %L769, !prof !0
L768:
  br label %L761  ; aggregate component bounds exceed the component index subtype
L769:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = icmp ne i32 %a1.first, 1
  %t42 = icmp ne i32 %a1.last, 8
  %t43 = or i1 %t41, %t42
  br i1 %t43, label %L770, label %L771, !prof !0
L770:
  br label %L761  ; aggregate component bounds do not equal component subtype
L771:
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t45 = getelementptr i8, ptr %t23, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t45, ptr %a.data, i64 8, i1 false)
  %t46 = getelementptr [8 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr @.bnd41, 1
  %t53 = icmp sle i32 1, 8
  %t54 = icmp slt i32 1, 1
  %t55 = icmp sgt i32 8, 2147483647
  %t56 = or i1 %t54, %t55  ; component bounds vs index subtype
  %t57 = and i1 %t53, %t56
  br i1 %t57, label %L772, label %L773, !prof !0
L772:
  br label %L761  ; aggregate component bounds exceed the component index subtype
L773:
  %a.bounds.58 = extractvalue {ptr, ptr} %fat.48, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = icmp ne i32 %a1.first.60, 1
  %t64 = icmp ne i32 %a1.last.62, 8
  %t65 = or i1 %t63, %t64
  br i1 %t65, label %L774, label %L775, !prof !0
L774:
  br label %L761  ; aggregate component bounds do not equal component subtype
L775:
  %a.data.66 = extractvalue {ptr, ptr} %fat.48, 0
  %t67 = getelementptr i8, ptr %t23, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %t67, ptr %a.data.66, i64 8, i1 false)
  %t68 = getelementptr [8 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr @.bnd42, 1
  %t75 = icmp sle i32 1, 8
  %t76 = icmp slt i32 1, 1
  %t77 = icmp sgt i32 8, 2147483647
  %t78 = or i1 %t76, %t77  ; component bounds vs index subtype
  %t79 = and i1 %t75, %t78
  br i1 %t79, label %L776, label %L777, !prof !0
L776:
  br label %L761  ; aggregate component bounds exceed the component index subtype
L777:
  %a.bounds.80 = extractvalue {ptr, ptr} %fat.70, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = icmp ne i32 %a1.first.82, 1
  %t86 = icmp ne i32 %a1.last.84, 8
  %t87 = or i1 %t85, %t86
  br i1 %t87, label %L778, label %L779, !prof !0
L778:
  br label %L761  ; aggregate component bounds do not equal component subtype
L779:
  %a.data.88 = extractvalue {ptr, ptr} %fat.70, 0
  %t89 = getelementptr i8, ptr %t23, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t89, ptr %a.data.88, i64 8, i1 false)
  %t90 = getelementptr [8 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd43, 1
  %t97 = icmp sle i32 1, 8
  %t98 = icmp slt i32 1, 1
  %t99 = icmp sgt i32 8, 2147483647
  %t100 = or i1 %t98, %t99  ; component bounds vs index subtype
  %t101 = and i1 %t97, %t100
  br i1 %t101, label %L780, label %L781, !prof !0
L780:
  br label %L761  ; aggregate component bounds exceed the component index subtype
L781:
  %a.bounds.102 = extractvalue {ptr, ptr} %fat.92, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = icmp ne i32 %a1.first.104, 1
  %t108 = icmp ne i32 %a1.last.106, 8
  %t109 = or i1 %t107, %t108
  br i1 %t109, label %L782, label %L783, !prof !0
L782:
  br label %L761  ; aggregate component bounds do not equal component subtype
L783:
  %a.data.110 = extractvalue {ptr, ptr} %fat.92, 0
  %t111 = getelementptr i8, ptr %t23, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %t111, ptr %a.data.110, i64 8, i1 false)
  store i1 true, ptr @sparrow__logs__format_line_s4274324660.elab  ; Format_Line body elaborated
  store i1 true, ptr @sparrow__logs__start_s4179053747.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__logs__add_s4075418929.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__logs__add_s3941665816.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__logs__milliseconds_image_s3417966994.elab  ; Milliseconds_Image body elaborated
  store i1 true, ptr @sparrow__logs__add_s3058316260.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__logs__write_s2980442583.elab  ; Write body elaborated
  store i1 true, ptr @sparrow__logs__write_out_s3462114318.elab  ; Write_Out body elaborated
  store i1 true, ptr @sparrow__logs__flush_s3825267641.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__logs__configure_output_s2632593752.elab  ; Configure_Output body elaborated
  store i1 true, ptr @sparrow__logs__log_s2918265702.elab  ; Log body elaborated
  store i1 true, ptr @sparrow__logs__debug_s3689801159.elab  ; Debug body elaborated
  store i1 true, ptr @sparrow__logs__info_s3689801159.elab  ; Info body elaborated
  store i1 true, ptr @sparrow__logs__warning_s3689801159.elab  ; Warning body elaborated
  store i1 true, ptr @sparrow__logs__error_s3689801159.elab  ; Error body elaborated
  ; [sparrow-logs.adb:441:4]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-logs.adb:443:7]
  ; CONST Wanted_Level : {ptr, ptr}
  ; apply To_Lower (function)
  ; apply Environment (function)
  %t114 = getelementptr [9 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd44, 1
  %t117 = getelementptr [4 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd45, 1
  %t120 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.116, {ptr, ptr} %fat.119)
  %t121 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t120)
  store {ptr, ptr} %t121, ptr %sparrow__logs__wanted_level_s12371  ; the object IS the result
  ; [sparrow-logs.adb:444:7]
  ; CONST Wanted_Format : {ptr, ptr}
  ; apply To_Lower (function)
  ; apply Environment (function)
  %t122 = getelementptr [10 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd46, 1
  %t125 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %t125, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr @.bnd47, 1
  %t128 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.124, {ptr, ptr} %fat.127)
  %t129 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t128)
  store {ptr, ptr} %t129, ptr %sparrow__logs__wanted_format_s12372  ; the object IS the result
  ; [sparrow-logs.adb:446:7]
  ; ASSIGN Threshold_Now :=
  ; [sparrow-logs.adb:446:25]
  ; IF expression (4 arm(s))
  ; -- condition of arm #1
  %t130 = load {ptr, ptr}, ptr %sparrow__logs__wanted_level_s12371
  %t131 = getelementptr [5 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.132 = insertvalue {ptr, ptr} undef, ptr %t131, 0
  %fat.133 = insertvalue {ptr, ptr} %fat.data.132, ptr @.bnd48, 1
  %a.bounds.134 = extractvalue {ptr, ptr} %t130, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = sext i32 %a1.first.136 to i64
  %t140 = sext i32 %a1.last.138 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %a.bounds.145 = extractvalue {ptr, ptr} %fat.133, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = sext i32 %a1.first.147 to i64
  %t151 = sext i32 %a1.last.149 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = icmp eq i64 %t144, %t155
  %a.data.157 = extractvalue {ptr, ptr} %t130, 0
  %a.data.158 = extractvalue {ptr, ptr} %fat.133, 0
  %t159 = icmp eq i64 %t144, 0
  %t160 = icmp eq i64 %t155, 0
  %t161 = and i1 %t159, %t160
  store i1 %t156, ptr %t162
  br i1 %t156, label %L785, label %L786
L785:
  %t163 = call i32 @memcmp (ptr %a.data.157, ptr %a.data.158, i64 %t144)
  %t164 = icmp eq i32 %t163, 0
  store i1 %t164, ptr %t162
  br label %L786
L786:
  %t165 = load i1, ptr %t162
  %t166 = or i1 %t161, %t165
  %t167 = zext i1 %t166 to i8
  %t168 = icmp ne i8 %t167, 0
  br i1 %t168, label %L787, label %L788  ; IF expression condition
L787:
  br label %L789
L789:
  br label %L784
L788:
  ; -- condition of arm #2
  %t170 = load {ptr, ptr}, ptr %sparrow__logs__wanted_level_s12371
  store i1 true, ptr %t171
  %t172 = getelementptr [7 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %t172, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr @.bnd49, 1
  %a.bounds.175 = extractvalue {ptr, ptr} %t170, 1
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.179 = load i32, ptr %a1.last.addr.178
  %t180 = sext i32 %a1.first.177 to i64
  %t181 = sext i32 %a1.last.179 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %a.bounds.186 = extractvalue {ptr, ptr} %fat.174, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = sext i32 %a1.first.188 to i64
  %t192 = sext i32 %a1.last.190 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = icmp eq i64 %t185, %t196
  %a.data.198 = extractvalue {ptr, ptr} %t170, 0
  %a.data.199 = extractvalue {ptr, ptr} %fat.174, 0
  %t200 = icmp eq i64 %t185, 0
  %t201 = icmp eq i64 %t196, 0
  %t202 = and i1 %t200, %t201
  store i1 %t197, ptr %t203
  br i1 %t197, label %L791, label %L792
L791:
  %t204 = call i32 @memcmp (ptr %a.data.198, ptr %a.data.199, i64 %t185)
  %t205 = icmp eq i32 %t204, 0
  store i1 %t205, ptr %t203
  br label %L792
L792:
  %t206 = load i1, ptr %t203
  %t207 = or i1 %t202, %t206
  %t208 = xor i1 %t207, 1
  %t209 = load i1, ptr %t171
  %t210 = and i1 %t209, %t208
  store i1 %t210, ptr %t171
  %t211 = load i1, ptr %t171
  br i1 %t211, label %L793, label %L790  ; try the next choice while none has matched
L793:
  %t212 = getelementptr [4 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.213 = insertvalue {ptr, ptr} undef, ptr %t212, 0
  %fat.214 = insertvalue {ptr, ptr} %fat.data.213, ptr @.bnd50, 1
  %a.bounds.215 = extractvalue {ptr, ptr} %t170, 1
  %a1.first.addr.216 = getelementptr inbounds i32, ptr %a.bounds.215, i32 0
  %a1.first.217 = load i32, ptr %a1.first.addr.216
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.215, i32 1
  %a1.last.219 = load i32, ptr %a1.last.addr.218
  %t220 = sext i32 %a1.first.217 to i64
  %t221 = sext i32 %a1.last.219 to i64
  %t222 = sub i64 %t221, %t220
  %t223 = add i64 %t222, 1
  %t224 = icmp sgt i64 %t220, %t221
  %t225 = select i1 %t224, i64 0, i64 %t223
  %a.bounds.226 = extractvalue {ptr, ptr} %fat.214, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = sext i32 %a1.first.228 to i64
  %t232 = sext i32 %a1.last.230 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %t237 = icmp eq i64 %t225, %t236
  %a.data.238 = extractvalue {ptr, ptr} %t170, 0
  %a.data.239 = extractvalue {ptr, ptr} %fat.214, 0
  %t240 = icmp eq i64 %t225, 0
  %t241 = icmp eq i64 %t236, 0
  %t242 = and i1 %t240, %t241
  store i1 %t237, ptr %t243
  br i1 %t237, label %L794, label %L795
L794:
  %t244 = call i32 @memcmp (ptr %a.data.238, ptr %a.data.239, i64 %t225)
  %t245 = icmp eq i32 %t244, 0
  store i1 %t245, ptr %t243
  br label %L795
L795:
  %t246 = load i1, ptr %t243
  %t247 = or i1 %t242, %t246
  %t248 = xor i1 %t247, 1
  %t249 = load i1, ptr %t171
  %t250 = and i1 %t249, %t248
  store i1 %t250, ptr %t171
  br label %L790
L790:
  %t251 = load i1, ptr %t171
  %t252 = xor i1 %t251, 1
  %t253 = zext i1 %t252 to i8
  %t254 = icmp ne i8 %t253, 0
  br i1 %t254, label %L796, label %L797  ; IF expression condition
L796:
  br label %L798
L798:
  br label %L784
L797:
  ; -- condition of arm #3
  %t256 = load {ptr, ptr}, ptr %sparrow__logs__wanted_level_s12371
  %t257 = getelementptr [5 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.258 = insertvalue {ptr, ptr} undef, ptr %t257, 0
  %fat.259 = insertvalue {ptr, ptr} %fat.data.258, ptr @.bnd51, 1
  %a.bounds.260 = extractvalue {ptr, ptr} %t256, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t265 = sext i32 %a1.first.262 to i64
  %t266 = sext i32 %a1.last.264 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %a.bounds.271 = extractvalue {ptr, ptr} %fat.259, 1
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.271, i32 0
  %a1.first.273 = load i32, ptr %a1.first.addr.272
  %a1.last.addr.274 = getelementptr inbounds i32, ptr %a.bounds.271, i32 1
  %a1.last.275 = load i32, ptr %a1.last.addr.274
  %t276 = sext i32 %a1.first.273 to i64
  %t277 = sext i32 %a1.last.275 to i64
  %t278 = sub i64 %t277, %t276
  %t279 = add i64 %t278, 1
  %t280 = icmp sgt i64 %t276, %t277
  %t281 = select i1 %t280, i64 0, i64 %t279
  %t282 = icmp eq i64 %t270, %t281
  %a.data.283 = extractvalue {ptr, ptr} %t256, 0
  %a.data.284 = extractvalue {ptr, ptr} %fat.259, 0
  %t285 = icmp eq i64 %t270, 0
  %t286 = icmp eq i64 %t281, 0
  %t287 = and i1 %t285, %t286
  store i1 %t282, ptr %t288
  br i1 %t282, label %L799, label %L800
L799:
  %t289 = call i32 @memcmp (ptr %a.data.283, ptr %a.data.284, i64 %t270)
  %t290 = icmp eq i32 %t289, 0
  store i1 %t290, ptr %t288
  br label %L800
L800:
  %t291 = load i1, ptr %t288
  %t292 = or i1 %t287, %t291
  %t293 = zext i1 %t292 to i8
  %t294 = icmp ne i8 %t293, 0
  br i1 %t294, label %L801, label %L802  ; IF expression condition
L801:
  br label %L803
L803:
  br label %L784
L802:
  br label %L804
L804:
  br label %L784
L784:
  %t297 = phi i8 [ 0, %L789 ], [ 2, %L798 ], [ 3, %L803 ], [ 1, %L804 ]
  store atomic volatile i8 %t297, ptr @sparrow__logs__threshold_now seq_cst, align 1  ; assignment
  ; [sparrow-logs.adb:450:7]
  ; ASSIGN Style_Now :=
  ; [sparrow-logs.adb:450:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t299 = load {ptr, ptr}, ptr %sparrow__logs__wanted_format_s12372
  %t300 = getelementptr [4 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.301 = insertvalue {ptr, ptr} undef, ptr %t300, 0
  %fat.302 = insertvalue {ptr, ptr} %fat.data.301, ptr @.bnd52, 1
  %a.bounds.303 = extractvalue {ptr, ptr} %t299, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %t308 = sext i32 %a1.first.305 to i64
  %t309 = sext i32 %a1.last.307 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %a.bounds.314 = extractvalue {ptr, ptr} %fat.302, 1
  %a1.first.addr.315 = getelementptr inbounds i32, ptr %a.bounds.314, i32 0
  %a1.first.316 = load i32, ptr %a1.first.addr.315
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.314, i32 1
  %a1.last.318 = load i32, ptr %a1.last.addr.317
  %t319 = sext i32 %a1.first.316 to i64
  %t320 = sext i32 %a1.last.318 to i64
  %t321 = sub i64 %t320, %t319
  %t322 = add i64 %t321, 1
  %t323 = icmp sgt i64 %t319, %t320
  %t324 = select i1 %t323, i64 0, i64 %t322
  %t325 = icmp eq i64 %t313, %t324
  %a.data.326 = extractvalue {ptr, ptr} %t299, 0
  %a.data.327 = extractvalue {ptr, ptr} %fat.302, 0
  %t328 = icmp eq i64 %t313, 0
  %t329 = icmp eq i64 %t324, 0
  %t330 = and i1 %t328, %t329
  store i1 %t325, ptr %t331
  br i1 %t325, label %L806, label %L807
L806:
  %t332 = call i32 @memcmp (ptr %a.data.326, ptr %a.data.327, i64 %t313)
  %t333 = icmp eq i32 %t332, 0
  store i1 %t333, ptr %t331
  br label %L807
L807:
  %t334 = load i1, ptr %t331
  %t335 = or i1 %t330, %t334
  %t336 = zext i1 %t335 to i8
  %t337 = icmp ne i8 %t336, 0
  br i1 %t337, label %L808, label %L809  ; IF expression condition
L808:
  br label %L810
L810:
  br label %L805
L809:
  br label %L811
L811:
  br label %L805
L805:
  %t340 = phi i8 [ 1, %L810 ], [ 0, %L811 ]
  store atomic volatile i8 %t340, ptr @sparrow__logs__style_now seq_cst, align 1  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  store i1 true, ptr @sparrow__logs.elab  ; Logs body elaborated
  ret void
}


; String constants
@sparrow__logs.elab = linkonce_odr global i1 false
@sparrow__logs___26_s4088468338.elab = linkonce_odr global i1 false
@sparrow__logs__field_s3890918758.elab = linkonce_odr global i1 false
@sparrow__logs__field_s3720745613.elab = linkonce_odr global i1 false
@sparrow__logs__field_s3738088511.elab = linkonce_odr global i1 false
@sparrow__logs__field_s4142691905.elab = linkonce_odr global i1 false
@sparrow__logs__log_s2918265702.elab = linkonce_odr global i1 false
@sparrow__logs__debug_s3689801159.elab = linkonce_odr global i1 false
@sparrow__logs__info_s3689801159.elab = linkonce_odr global i1 false
@sparrow__logs__warning_s3689801159.elab = linkonce_odr global i1 false
@sparrow__logs__error_s3689801159.elab = linkonce_odr global i1 false
@sparrow__logs__enabled_s2965963150.elab = linkonce_odr global i1 false
@sparrow__logs__start_s4179053747.elab = linkonce_odr global i1 false
@sparrow__logs__add_s4075418929.elab = linkonce_odr global i1 false
@sparrow__logs__add_s3941665816.elab = linkonce_odr global i1 false
@sparrow__logs__add_s3058316260.elab = linkonce_odr global i1 false
@sparrow__logs__write_s2980442583.elab = linkonce_odr global i1 false
@sparrow__logs__format_line_s4274324660.elab = linkonce_odr global i1 false
@sparrow__logs__configure_s2561426150.elab = linkonce_odr global i1 false
@sparrow__logs__configure_output_s2632593752.elab = linkonce_odr global i1 false
@sparrow__logs__flush_s3825267641.elab = linkonce_odr global i1 false
@sparrow__logs__set_sink_s3361721162.elab = linkonce_odr global i1 false
@sparrow__logs__clean_s2511072277.elab = linkonce_odr global i1 false
@sparrow__logs__is_clean_s3862502820.elab = linkonce_odr global i1 false
@sparrow__logs__make_s4114847253.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str1 = private unnamed_addr constant [4 x i8] c"true", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [5 x i8] c"false", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__logs__milliseconds_image_s3417966994.elab = linkonce_odr global i1 false
@sparrow__logs__put_s4114229120.elab = linkonce_odr global i1 false
@sparrow__logs__put_s2933835437.elab = linkonce_odr global i1 false
@sparrow__logs__put_json_s4114229120.elab = linkonce_odr global i1 false
@put_code_s12181.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [2 x i8] c"\5C\22", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [2 x i8] c"\5C\5C", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [2 x i8] c"\5Cn", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [2 x i8] c"\5Cr", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [2 x i8] c"\5Ct", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"\5Cu00", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__logs__put_text_value_s4114229120.elab = linkonce_odr global i1 false
@sparrow__logs__put_message_s4114229120.elab = linkonce_odr global i1 false
@sparrow__logs__level_name_s2601744239.elab = linkonce_odr global i1 false
@.str9 = private unnamed_addr constant [5 x i8] c"debug", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"info", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [7 x i8] c"warning", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__logs__timestamp_s3376723893.elab = linkonce_odr global i1 false
@sparrow__logs__format_into_s4290586569.elab = linkonce_odr global i1 false
@.str13 = private unnamed_addr constant [9 x i8] c"{\22time\22:\22", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [11 x i8] c"\22,\22level\22:\22", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [13 x i8] c"\22,\22message\22:\22", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [2 x i8] c",\22", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [2 x i8] c"\22:", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__logs__worst_length_s4005523293.elab = linkonce_odr global i1 false
@__ada_pool.text_access_s12227 = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of text_access_s12227
@.str18 = private unnamed_addr constant [9 x i8] c"{\22time\22:\22", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [11 x i8] c"\22,\22level\22:\22", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [13 x i8] c"\22,\22message\22:\22", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@sparrow__logs__room_for_s3234037880.elab = linkonce_odr global i1 false
@sparrow__logs__put_name_s3813611209.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [2 x i8] c",\22", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [2 x i8] c"\22:", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__logs__add_number_s4075418929.elab = linkonce_odr global i1 false
@.str23 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__logs__write_out_s3462114318.elab = linkonce_odr global i1 false
@.str26 = private unnamed_addr constant [17 x i8] c",\22truncated\22:true", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [15 x i8] c" truncated=true", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [8 x i8] c"DEBUG   ", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [8 x i8] c"INFO    ", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [8 x i8] c"WARNING ", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [8 x i8] c"ERROR   ", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [9 x i8] c"LOG_LEVEL", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [4 x i8] c"info", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [10 x i8] c"LOG_FORMAT", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [4 x i8] c"text", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [5 x i8] c"debug", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [7 x i8] c"warning", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [4 x i8] c"warn", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [4 x i8] c"json", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1203, label %L1202, !prof !1  ; stack extent probe
L1202:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1203
L1203:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1205, label %L1204, !prof !1
L1204:
  br label %L1206
L1206:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1205:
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
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 4}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 3}
