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
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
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

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_lock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %cur = load atomic i32, ptr %lw acquire, align 4
  %free = icmp sge i32 %cur, 0
  br i1 %free, label %join, label %busy
join:
  %next = add i32 %cur, 1
  %got = cmpxchg ptr %lw, i32 %cur, i32 %next acquire monotonic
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
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 -1, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  %was = atomicrmw sub ptr %lw, i32 1 seq_cst
  %last = icmp eq i32 %was, 1
  br i1 %last, label %wake, label %out
wake:
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  br label %out
out:
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)
declare void @sparrow__buffers__free_s3262354864(ptr nonnull)
declare void @sparrow__buffers__allocate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__truncate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)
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

; Protected type: Member_List

; ============================================================
; PROCEDURE Post
  ; [sparrow-http-streams.adb:7:4]
; ============================================================
define void @sparrow__http__streams__post_s2431499400(ptr nonnull readonly dereferenceable(16) %p0, i8 %p1, {ptr, ptr} %p2, i8 %p3) {
entry:
  %kind_s12655 = alloca i8
  %data_s12656 = alloca {ptr, ptr}
  %binary_s12657 = alloca i8
  %item_s12658 = alloca ptr, align 8
  %t65 = alloca [45 x i8]  ; array aggregate
  %t159 = alloca i64  ; element index
  %t231 = alloca i64  ; element index
  %t238 = alloca [32 x i8]  ; array aggregate
  %t422 = alloca ptr  ; copy-in/copy-out temp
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
  %target_s12654 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %kind_s12655
  store {ptr, ptr} %p2, ptr %data_s12656
  store i8 %p3, ptr %binary_s12657
  ; [sparrow-http-streams.adb:8:7]
  ; VAR Item : ptr
  store ptr null, ptr %item_s12658  ; default null
  ; [sparrow-http-streams.adb:10:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Live (function)
  %t6 = call i8 @sparrow__http__delivery__is_live_s3565073231(ptr %target_s12654)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-streams.adb:11:10]
  ; RETURN from Post
  ret void
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-http-streams.adb:13:7]
  ; ASSIGN Item :=
  %t12 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__delivery__job_access, i64 1894)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t12, i8 0, i64 1894, i1 false)  ; access subcomponents = null
  %t14 = getelementptr i8, ptr %t12, i64 0  ; Kind default
  store i8 0, ptr %t14
  %t16 = getelementptr i8, ptr %t12, i64 1732  ; Binary default
  store i8 0, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L7, label %L6, !prof !1
L6:
  br label %L8
L8:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L7:
  %t24 = getelementptr i8, ptr %t12, i64 1733  ; Endpoint default
  store i32 %t17, ptr %t24
  %t25 = add i32 0, 1
  %t28 = icmp sge i32 %t25, 1
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L10, label %L9, !prof !1
L9:
  br label %L8  ; bound check
L10:
  %t31 = getelementptr i8, ptr %t12, i64 1737  ; Reactor default
  store i32 %t25, ptr %t31
  %t32 = add i32 0, 1
  %t35 = icmp sge i32 %t32, 1
  %t36 = icmp sle i32 %t32, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L12, label %L11, !prof !1
L11:
  br label %L8  ; bound check
L12:
  %t38 = getelementptr i8, ptr %t12, i64 1741  ; Slot default
  store i32 %t32, ptr %t38
  %t39 = add i32 0, 0
  %t42 = icmp sge i32 %t39, 0
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L14, label %L13, !prof !1
L13:
  br label %L8  ; bound check
L14:
  %t45 = getelementptr i8, ptr %t12, i64 1745  ; Generation default
  store i32 %t39, ptr %t45
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L16, label %L15, !prof !1
L15:
  br label %L8  ; bound check
L16:
  %t52 = getelementptr i8, ptr %t12, i64 1749  ; Stream default
  store i32 %t46, ptr %t52
  %t54 = getelementptr i8, ptr %t12, i64 1753  ; Trace default
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr @sparrow__http__no_trace, i64 133, i1 false)  ; Trace default memcpy
  %t55 = getelementptr i8, ptr %t12, i64 1  ; Request
  %t56 = add i32 0, 0
  %t59 = icmp sge i32 %t56, 0
  %t60 = icmp sle i32 %t56, 8
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L18, label %L17, !prof !1
L17:
  br label %L8  ; bound check
L18:
  %t62 = getelementptr i8, ptr %t55, i64 1438  ; Parameter_Total default
  store i32 %t56, ptr %t62
  %t64 = getelementptr i8, ptr %t55, i64 1601  ; Streamed default
  store i8 0, ptr %t64
  call void @llvm.memset.p0.i64(ptr %t65, i8 32, i64 45, i1 false)  ; aggregate components 0 .. 44
  %t68 = icmp ne i32 1, 1
  br i1 %t68, label %L19, label %L20, !prof !0
L19:
  br label %L8  ; record component array default does not slide
L20:
  %t69 = getelementptr i8, ptr %t55, i64 1602  ; Client default
  call void @llvm.memcpy.p0.p0.i64(ptr %t69, ptr %t65, i64 45, i1 false)  ; Client default memcpy
  %t70 = add i32 0, 0
  %t73 = icmp sge i32 %t70, 0
  %t74 = icmp sle i32 %t70, 45
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L22, label %L21, !prof !1
L21:
  br label %L8  ; bound check
L22:
  %t76 = getelementptr i8, ptr %t55, i64 1647  ; Client_Length default
  store i32 %t70, ptr %t76
  %t77 = getelementptr i8, ptr %t55, i64 0  ; Bytes
  %t78 = add i32 0, 0
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L24, label %L23, !prof !1
L23:
  br label %L8  ; bound check
L24:
  %t84 = getelementptr i8, ptr %t77, i64 16  ; Length default
  store i32 %t78, ptr %t84
  %t86 = getelementptr i8, ptr %t77, i64 20  ; Overflowed default
  store i8 0, ptr %t86
  %t87 = getelementptr i8, ptr %t77, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t87  ; access default = null
  %t88 = getelementptr i8, ptr %t55, i64 21  ; Head
  %t90 = getelementptr i8, ptr %t88, i64 0  ; Outcome
  store i8 1, ptr %t90
  %t93 = sext i8 1 to i32
  %t94 = icmp sge i32 %t93, 0
  %t95 = icmp sle i32 %t93, 2
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L26, label %L25, !prof !1
L25:
  br label %L8  ; bound check
L26:
  %t97 = getelementptr i8, ptr %t88, i64 0  ; field
  %t98 = load i8, ptr %t97  ; .Outcome
  %t99 = getelementptr i8, ptr %t88, i64 0  ; Outcome disc bind
  %t101 = icmp eq i8 %t98, 0
  br i1 %t101, label %L27, label %L28
L27:
  br label %L28
L28:
  %t103 = icmp eq i8 %t98, 0
  br i1 %t103, label %L29, label %L30
L29:
  %t104 = getelementptr i8, ptr %t88, i64 2  ; Verb_Text
  %t105 = add i32 0, 1
  %t108 = icmp sge i32 %t105, 1
  %t109 = icmp sle i32 %t105, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L32, label %L31, !prof !1
L31:
  br label %L8  ; bound check
L32:
  %t111 = getelementptr i8, ptr %t104, i64 0  ; First default
  store i32 %t105, ptr %t111
  %t112 = add i32 0, 0
  %t115 = icmp sge i32 %t112, 0
  %t116 = icmp sle i32 %t112, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L34, label %L33, !prof !1
L33:
  br label %L8  ; bound check
L34:
  %t118 = getelementptr i8, ptr %t104, i64 4  ; Last default
  store i32 %t112, ptr %t118
  br label %L30
L30:
  %t120 = icmp eq i8 %t98, 0
  br i1 %t120, label %L35, label %L36
L35:
  %t121 = getelementptr i8, ptr %t88, i64 10  ; Path
  %t122 = add i32 0, 1
  %t125 = icmp sge i32 %t122, 1
  %t126 = icmp sle i32 %t122, 2147483647
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L38, label %L37, !prof !1
L37:
  br label %L8  ; bound check
L38:
  %t128 = getelementptr i8, ptr %t121, i64 0  ; First default
  store i32 %t122, ptr %t128
  %t129 = add i32 0, 0
  %t132 = icmp sge i32 %t129, 0
  %t133 = icmp sle i32 %t129, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L40, label %L39, !prof !1
L39:
  br label %L8  ; bound check
L40:
  %t135 = getelementptr i8, ptr %t121, i64 4  ; Last default
  store i32 %t129, ptr %t135
  br label %L36
L36:
  %t137 = icmp eq i8 %t98, 0
  br i1 %t137, label %L41, label %L42
L41:
  %t138 = getelementptr i8, ptr %t88, i64 18  ; Query
  %t139 = add i32 0, 1
  %t142 = icmp sge i32 %t139, 1
  %t143 = icmp sle i32 %t139, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L44, label %L43, !prof !1
L43:
  br label %L8  ; bound check
L44:
  %t145 = getelementptr i8, ptr %t138, i64 0  ; First default
  store i32 %t139, ptr %t145
  %t146 = add i32 0, 0
  %t149 = icmp sge i32 %t146, 0
  %t150 = icmp sle i32 %t146, 2147483647
  %t151 = and i1 %t149, %t150
  br i1 %t151, label %L46, label %L45, !prof !1
L45:
  br label %L8  ; bound check
L46:
  %t152 = getelementptr i8, ptr %t138, i64 4  ; Last default
  store i32 %t146, ptr %t152
  br label %L42
L42:
  %t154 = icmp eq i8 %t98, 0
  br i1 %t154, label %L47, label %L48
L47:
  %t157 = getelementptr i8, ptr %t88, i64 26  ; Headers
  %t161 = icmp uge i64 0, 64
  br i1 %t161, label %L52, label %L49, !prof !5  ; -> loop.exit / loop.init
L49:
  store i64 0, ptr %t159
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L50
L50:
  %t163 = load i64, ptr %t159
  %t164 = mul i64 %t163, 16
  %t165 = getelementptr i8, ptr %t157, i64 %t164
  %t166 = getelementptr i8, ptr %t165, i64 0  ; Name
  %t167 = add i32 0, 1
  %t170 = icmp sge i32 %t167, 1
  %t171 = icmp sle i32 %t167, 2147483647
  %t172 = and i1 %t170, %t171
  br i1 %t172, label %L54, label %L53, !prof !1
L53:
  br label %L8  ; bound check
L54:
  %t173 = getelementptr i8, ptr %t166, i64 0  ; First default
  store i32 %t167, ptr %t173
  %t174 = add i32 0, 0
  %t177 = icmp sge i32 %t174, 0
  %t178 = icmp sle i32 %t174, 2147483647
  %t179 = and i1 %t177, %t178
  br i1 %t179, label %L56, label %L55, !prof !1
L55:
  br label %L8  ; bound check
L56:
  %t180 = getelementptr i8, ptr %t166, i64 4  ; Last default
  store i32 %t174, ptr %t180
  %t181 = getelementptr i8, ptr %t165, i64 8  ; Value
  %t182 = add i32 0, 1
  %t185 = icmp sge i32 %t182, 1
  %t186 = icmp sle i32 %t182, 2147483647
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L58, label %L57, !prof !1
L57:
  br label %L8  ; bound check
L58:
  %t188 = getelementptr i8, ptr %t181, i64 0  ; First default
  store i32 %t182, ptr %t188
  %t189 = add i32 0, 0
  %t192 = icmp sge i32 %t189, 0
  %t193 = icmp sle i32 %t189, 2147483647
  %t194 = and i1 %t192, %t193
  br i1 %t194, label %L60, label %L59, !prof !1
L59:
  br label %L8  ; bound check
L60:
  %t195 = getelementptr i8, ptr %t181, i64 4  ; Last default
  store i32 %t189, ptr %t195
  br label %L51
L51:
  %t196 = add nuw i64 %t163, 1
  store i64 %t196, ptr %t159
  %t197 = icmp ult i64 %t196, 64
  br i1 %t197, label %L50, label %L52
L52:
  br label %L48
L48:
  %t199 = icmp eq i8 %t98, 0
  br i1 %t199, label %L61, label %L62
L61:
  br label %L62
L62:
  %t201 = icmp eq i8 %t98, 0
  br i1 %t201, label %L63, label %L64
L63:
  br label %L64
L64:
  %t203 = icmp eq i8 %t98, 0
  br i1 %t203, label %L65, label %L66
L65:
  br label %L66
L66:
  %t205 = icmp eq i8 %t98, 0
  br i1 %t205, label %L67, label %L68
L67:
  br label %L68
L68:
  %t207 = icmp eq i8 %t98, 0
  br i1 %t207, label %L69, label %L70
L69:
  br label %L70
L70:
  %t209 = icmp eq i8 %t98, 2
  br i1 %t209, label %L71, label %L72
L71:
  br label %L72
L72:
  %t211 = icmp eq i8 %t98, 0
  br i1 %t211, label %L73, label %L74
L73:
  %t214 = icmp sgt i8 1, 64
  br i1 %t214, label %L75, label %L76
L76:
  %t217 = sext i8 1 to i32
  %t218 = icmp sge i32 %t217, 1
  %t219 = icmp sle i32 %t217, 64
  %t220 = and i1 %t218, %t219
  br i1 %t220, label %L78, label %L77, !prof !1
L77:
  br label %L8  ; bound check
L78:
  %t223 = sext i8 64 to i32
  %t224 = icmp sge i32 %t223, 1
  %t225 = icmp sle i32 %t223, 64
  %t226 = and i1 %t224, %t225
  br i1 %t226, label %L80, label %L79, !prof !1
L79:
  br label %L8  ; bound check
L80:
  br label %L75
L75:
  br label %L74
L74:
  %t229 = getelementptr i8, ptr %t55, i64 1086  ; Parameters
  %t233 = icmp uge i64 0, 8
  br i1 %t233, label %L84, label %L81, !prof !5  ; -> loop.exit / loop.init
L81:
  store i64 0, ptr %t231
  %iteration.mark.234 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L82
L82:
  %t235 = load i64, ptr %t231
  %t236 = mul i64 %t235, 44
  %t237 = getelementptr i8, ptr %t229, i64 %t236
  call void @llvm.memset.p0.i64(ptr %t238, i8 32, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t241 = icmp ne i32 1, 1
  br i1 %t241, label %L85, label %L86, !prof !0
L85:
  br label %L8  ; record component array default does not slide
L86:
  %t242 = getelementptr i8, ptr %t237, i64 0  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t242, ptr %t238, i64 32, i1 false)  ; Name default memcpy
  %t243 = add i32 0, 0
  %t246 = icmp sge i32 %t243, 0
  %t247 = icmp sle i32 %t243, 32
  %t248 = and i1 %t246, %t247
  br i1 %t248, label %L88, label %L87, !prof !1
L87:
  br label %L8  ; bound check
L88:
  %t249 = getelementptr i8, ptr %t237, i64 32  ; Name_Length default
  store i32 %t243, ptr %t249
  %t252 = getelementptr i8, ptr %t237, i64 36  ; Value
  %t253 = add i32 0, 1
  %t256 = icmp sge i32 %t253, 1
  %t257 = icmp sle i32 %t253, 2147483647
  %t258 = and i1 %t256, %t257
  br i1 %t258, label %L90, label %L89, !prof !1
L89:
  br label %L8  ; bound check
L90:
  %t259 = getelementptr i8, ptr %t252, i64 0  ; First default
  store i32 %t253, ptr %t259
  %t260 = add i32 0, 0
  %t263 = icmp sge i32 %t260, 0
  %t264 = icmp sle i32 %t260, 2147483647
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L92, label %L91, !prof !1
L91:
  br label %L8  ; bound check
L92:
  %t266 = getelementptr i8, ptr %t252, i64 4  ; Last default
  store i32 %t260, ptr %t266
  br label %L83
L83:
  %t267 = add nuw i64 %t235, 1
  store i64 %t267, ptr %t231
  %t268 = icmp ult i64 %t267, 8
  br i1 %t268, label %L82, label %L84
L84:
  %t269 = getelementptr i8, ptr %t55, i64 1442  ; Called
  %t271 = getelementptr i8, ptr %t269, i64 0  ; Worker default
  store i16 0, ptr %t271
  %t272 = add i32 0, 0
  %t273 = getelementptr i8, ptr %t269, i64 2  ; Now default
  %t274 = sext i32 %t272 to i64
  store i64 %t274, ptr %t273
  %t276 = getelementptr i8, ptr %t269, i64 10  ; Connection default
  call void @llvm.memcpy.p0.p0.i64(ptr %t276, ptr @sparrow__http__no_connection, i64 16, i1 false)  ; Connection default memcpy
  %t278 = getelementptr i8, ptr %t269, i64 26  ; Trace default
  call void @llvm.memcpy.p0.p0.i64(ptr %t278, ptr @sparrow__http__no_trace, i64 133, i1 false)  ; Trace default memcpy
  %t281 = getelementptr i8, ptr %t12, i64 1652  ; Response
  %t283 = getelementptr i8, ptr %t281, i64 0  ; Status default
  store i16 200, ptr %t283
  %t285 = getelementptr i8, ptr %t281, i64 44  ; Close default
  store i8 0, ptr %t285
  %t287 = getelementptr i8, ptr %t281, i64 45  ; Mode default
  store i8 0, ptr %t287
  %t289 = getelementptr i8, ptr %t281, i64 46  ; Heartbeat default
  store i8 0, ptr %t289
  %t290 = add i32 0, 0
  %t293 = icmp sge i32 %t290, 0
  %t294 = icmp sle i32 %t290, 2147483647
  %t295 = and i1 %t293, %t294
  br i1 %t295, label %L94, label %L93, !prof !1
L93:
  br label %L8  ; bound check
L94:
  %t296 = getelementptr i8, ptr %t281, i64 47  ; Endpoint default
  store i32 %t290, ptr %t296
  %t297 = getelementptr i8, ptr %t281, i64 2  ; Headers
  %t298 = add i32 0, 0
  %t301 = icmp sge i32 %t298, 0
  %t302 = icmp sle i32 %t298, 2147483647
  %t303 = and i1 %t301, %t302
  br i1 %t303, label %L96, label %L95, !prof !1
L95:
  br label %L8  ; bound check
L96:
  %t304 = getelementptr i8, ptr %t297, i64 16  ; Length default
  store i32 %t298, ptr %t304
  %t306 = getelementptr i8, ptr %t297, i64 20  ; Overflowed default
  store i8 0, ptr %t306
  %t307 = getelementptr i8, ptr %t297, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t307  ; access default = null
  %t308 = getelementptr i8, ptr %t281, i64 23  ; Content
  %t309 = add i32 0, 0
  %t312 = icmp sge i32 %t309, 0
  %t313 = icmp sle i32 %t309, 2147483647
  %t314 = and i1 %t312, %t313
  br i1 %t314, label %L98, label %L97, !prof !1
L97:
  br label %L8  ; bound check
L98:
  %t315 = getelementptr i8, ptr %t308, i64 16  ; Length default
  store i32 %t309, ptr %t315
  %t317 = getelementptr i8, ptr %t308, i64 20  ; Overflowed default
  store i8 0, ptr %t317
  %t318 = getelementptr i8, ptr %t308, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t318  ; access default = null
  %t319 = getelementptr i8, ptr %t12, i64 1703  ; Action
  store ptr null, ptr %t319  ; access default = null
  %t320 = getelementptr i8, ptr %t12, i64 1711  ; Data
  %t321 = add i32 0, 0
  %t324 = icmp sge i32 %t321, 0
  %t325 = icmp sle i32 %t321, 2147483647
  %t326 = and i1 %t324, %t325
  br i1 %t326, label %L100, label %L99, !prof !1
L99:
  br label %L8  ; bound check
L100:
  %t327 = getelementptr i8, ptr %t320, i64 16  ; Length default
  store i32 %t321, ptr %t327
  %t329 = getelementptr i8, ptr %t320, i64 20  ; Overflowed default
  store i8 0, ptr %t329
  %t330 = getelementptr i8, ptr %t320, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t330  ; access default = null
  %t331 = getelementptr i8, ptr %t12, i64 1886  ; Next
  store ptr null, ptr %t331  ; access default = null
  store ptr %t12, ptr %item_s12658  ; assignment
  ; [sparrow-http-streams.adb:14:7]
  ; ASSIGN .Kind :=
  %t333 = load ptr, ptr %item_s12658
  %t334 = icmp eq ptr %t333, null
  br i1 %t334, label %L101, label %L102, !prof !0
L101:
  br label %L8  ; access check (null dereference)
L102:
  %t335 = getelementptr i8, ptr %t333, i64 0  ; field
  %t336 = load i8, ptr %kind_s12655, !range !7
  ; bound check omitted: the operands confine the value to Job_Kind
  store i8 %t336, ptr %t335  ; assignment
  ; [sparrow-http-streams.adb:15:7]
  ; ASSIGN .Binary :=
  %t337 = load ptr, ptr %item_s12658
  %t338 = icmp eq ptr %t337, null
  br i1 %t338, label %L103, label %L104, !prof !0
L103:
  br label %L8  ; access check (null dereference)
L104:
  %t339 = getelementptr i8, ptr %t337, i64 1732  ; field
  %t340 = load i8, ptr %binary_s12657, !range !8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t340, ptr %t339  ; assignment
  ; [sparrow-http-streams.adb:16:7]
  ; ASSIGN .Reactor :=
  %t341 = load ptr, ptr %item_s12658
  %t342 = icmp eq ptr %t341, null
  br i1 %t342, label %L105, label %L106, !prof !0
L105:
  br label %L8  ; access check (null dereference)
L106:
  %t343 = getelementptr i8, ptr %t341, i64 1737  ; field
  %t345 = getelementptr i8, ptr %target_s12654, i64 0  ; field
  %t346 = load i32, ptr %t345  ; .Reactor
  %t349 = icmp sge i32 %t346, 1
  %t350 = icmp sle i32 %t346, 2147483647
  %t351 = and i1 %t349, %t350
  br i1 %t351, label %L108, label %L107, !prof !1
L107:
  br label %L8  ; bound check
L108:
  store i32 %t346, ptr %t343  ; assignment
  ; [sparrow-http-streams.adb:17:7]
  ; ASSIGN .Slot :=
  %t352 = load ptr, ptr %item_s12658
  %t353 = icmp eq ptr %t352, null
  br i1 %t353, label %L109, label %L110, !prof !0
L109:
  br label %L8  ; access check (null dereference)
L110:
  %t354 = getelementptr i8, ptr %t352, i64 1741  ; field
  %t356 = getelementptr i8, ptr %target_s12654, i64 4  ; field
  %t357 = load i32, ptr %t356  ; .Slot
  %t360 = icmp sge i32 %t357, 1
  %t361 = icmp sle i32 %t357, 2147483647
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L112, label %L111, !prof !1
L111:
  br label %L8  ; bound check
L112:
  store i32 %t357, ptr %t354  ; assignment
  ; [sparrow-http-streams.adb:18:7]
  ; ASSIGN .Generation :=
  %t363 = load ptr, ptr %item_s12658
  %t364 = icmp eq ptr %t363, null
  br i1 %t364, label %L113, label %L114, !prof !0
L113:
  br label %L8  ; access check (null dereference)
L114:
  %t365 = getelementptr i8, ptr %t363, i64 1745  ; field
  %t367 = getelementptr i8, ptr %target_s12654, i64 8  ; field
  %t368 = load i32, ptr %t367  ; .Generation
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t368, ptr %t365  ; assignment
  ; [sparrow-http-streams.adb:19:7]
  ; ASSIGN .Stream :=
  %t369 = load ptr, ptr %item_s12658
  %t370 = icmp eq ptr %t369, null
  br i1 %t370, label %L115, label %L116, !prof !0
L115:
  br label %L8  ; access check (null dereference)
L116:
  %t371 = getelementptr i8, ptr %t369, i64 1749  ; field
  %t373 = getelementptr i8, ptr %target_s12654, i64 12  ; field
  %t374 = load i32, ptr %t373  ; .Stream
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t374, ptr %t371  ; assignment
  ; [sparrow-http-streams.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t376 = load {ptr, ptr}, ptr %data_s12656
  %a.bounds = extractvalue {ptr, ptr} %t376, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t382 = sext i32 %a1.first to i64
  %t383 = sext i32 %a1.last to i64
  %t384 = sub i64 %t383, %t382
  %t385 = add i64 %t384, 1
  %t386 = icmp sgt i64 %t382, %t383
  %t387 = select i1 %t386, i64 0, i64 %t385
  %t388 = add i32 0, 0
  %t390 = sext i32 %t388 to i64
  %t389 = icmp sgt i64 %t387, %t390
  %t391 = zext i1 %t389 to i8
  %t392 = icmp ne i8 %t391, 0
  br i1 %t392, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-http-streams.adb:21:10]
  ; CALL Allocate
  ; apply Allocate (procedure)
  %t393 = load ptr, ptr %item_s12658
  %t394 = icmp eq ptr %t393, null
  br i1 %t394, label %L120, label %L121, !prof !0
L120:
  br label %L8  ; access check (null dereference)
L121:
  %t395 = getelementptr i8, ptr %t393, i64 1711  ; field
  %t397 = load {ptr, ptr}, ptr %data_s12656
  %a.bounds.398 = extractvalue {ptr, ptr} %t397, 1
  %a1.first.addr.399 = getelementptr inbounds i32, ptr %a.bounds.398, i32 0
  %a1.first.400 = load i32, ptr %a1.first.addr.399
  %a1.last.addr.401 = getelementptr inbounds i32, ptr %a.bounds.398, i32 1
  %a1.last.402 = load i32, ptr %a1.last.addr.401
  %t403 = sext i32 %a1.first.400 to i64
  %t404 = sext i32 %a1.last.402 to i64
  %t405 = sub i64 %t404, %t403
  %t406 = add i64 %t405, 1
  %t407 = icmp sgt i64 %t403, %t404
  %t408 = select i1 %t407, i64 0, i64 %t406
  %t411 = sext i32 1 to i64
  %t412 = sext i32 2147483647 to i64
  %t413 = icmp sge i64 %t408, %t411
  %t414 = icmp sle i64 %t408, %t412
  %t415 = and i1 %t413, %t414
  br i1 %t415, label %L123, label %L122, !prof !1
L122:
  br label %L8  ; bound check
L123:
  %t416 = trunc i64 %t408 to i32
  call void @sparrow__buffers__allocate_s2906297748(ptr %t395, i32 %t416)
  ; [sparrow-http-streams.adb:22:10]
  ; CALL Append
  ; apply Append (procedure)
  %t417 = load ptr, ptr %item_s12658
  %t418 = icmp eq ptr %t417, null
  br i1 %t418, label %L124, label %L125, !prof !0
L124:
  br label %L8  ; access check (null dereference)
L125:
  %t419 = getelementptr i8, ptr %t417, i64 1711  ; field
  %t420 = load {ptr, ptr}, ptr %data_s12656
  call void @sparrow__buffers__append_s3228682939(ptr %t419, {ptr, ptr} %t420)
  br label %L117
L119:
  br label %L117
  ; -- END IF
L117:
  ; [sparrow-http-streams.adb:24:7]
  ; CALL Post
  ; apply Post (procedure)
  %t423 = load ptr, ptr %item_s12658
  store ptr %t423, ptr %t422  ; copy-in
  call void @sparrow__http__delivery__post_s3915727076(ptr %t422)
  %t424 = load ptr, ptr %t422  ; copy-out
  store ptr %t424, ptr %item_s12658  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-http-streams.adb:27:4]
; ============================================================
define void @sparrow__http__streams__send_s4037670866(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) {
entry:
  %text_s12660 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L127, label %L126, !prof !1  ; stack extent probe
L126:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L127
L127:
  %target_s12659 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12660
  ; [sparrow-http-streams.adb:28:7]
  ; CALL Post
  ; apply Post (procedure)
  ; apply Str (type conversion)
  %t7 = load {ptr, ptr}, ptr %text_s12660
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
  br i1 %t23, label %L128, label %L129, !prof !0
L128:
  br label %L130
L130:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; array bound outside target index subtype
  unreachable
L129:
  call void @sparrow__http__streams__post_s2431499400(ptr %target_s12659, i8 1, {ptr, ptr} %t7, i8 0)
  ret void
}


; ============================================================
; PROCEDURE Send_Bytes
  ; [sparrow-http-streams.adb:31:4]
; ============================================================
define void @sparrow__http__streams__send_bytes_s2175346872(ptr nonnull readonly dereferenceable(16) %p0, {ptr, ptr} %p1) {
entry:
  %data_s12662 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L132, label %L131, !prof !1  ; stack extent probe
L131:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L132
L132:
  %target_s12661 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12662
  ; [sparrow-http-streams.adb:32:7]
  ; CALL Post
  ; apply Post (procedure)
  %t7 = load {ptr, ptr}, ptr %data_s12662
  call void @sparrow__http__streams__post_s2431499400(ptr %target_s12661, i8 1, {ptr, ptr} %t7, i8 1)
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-http-streams.adb:35:4]
; ============================================================
define void @sparrow__http__streams__close_s3100738348(ptr nonnull readonly dereferenceable(16) %p0) {
entry:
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
  %target_s12663 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:36:7]
  ; CALL Post
  ; apply Post (procedure)
  %t7 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__http__streams__post_s2431499400(ptr %target_s12663, i8 2, {ptr, ptr} %fat, i8 0)
  ret void
}


; ============================================================
; FUNCTION Is_Open
  ; [sparrow-http-streams.adb:39:4]
; ============================================================
define i8 @sparrow__http__streams__is_open_s3565073231(ptr nonnull readonly dereferenceable(16) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L136, label %L135, !prof !1  ; stack extent probe
L135:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L136
L136:
  %target_s12664 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:39:73]
  ; RETURN from Is_Open
  ; apply Is_Live (function)
  %t6 = call i8 @sparrow__http__delivery__is_live_s3565073231(ptr %target_s12664)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t6
}


; Protected body: Member_List

; ============================================================
; PROCEDURE Add
  ; [sparrow-http-streams.adb:45:7]
; ============================================================
define void @sparrow__http__streams__member_list__add_s4189535001(ptr %__po, ptr nonnull readonly nocapture dereferenceable(16) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12667 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L138, label %L137, !prof !1  ; stack extent probe
L137:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L138
L138:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__streams__member_list__capacity_s12647 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__http__streams__member_list__capacity_s12647
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__http__streams__member_list__items_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__http__streams__member_list__items_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = mul i64 %t30, 16  ; * element size
  %t32 = add i64 %t20, %t31
  %t33 = getelementptr i8, ptr %__po, i64 %t32  ; placed field
  %sparrow__http__streams__member_list__total_s0 = getelementptr i8, ptr %t33, i64 0  ; protected component, placed by the discriminants
  %member_s12665 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %added_s12666 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:46:10]
  ; CALL Prune
  ; apply Prune (procedure)
  %t34 = load i1, ptr @sparrow__http__streams__member_list__prune_s3825267641.elab  ; access-before-elaboration flag of Prune
  br i1 %t34, label %L140, label %L139, !prof !1
L139:
  br label %L141
L141:
  %t35 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t35)  ; subprogram body not yet elaborated
  unreachable
L140:
  call void @sparrow__http__streams__member_list__prune_s3825267641(ptr %__po)
  ; [sparrow-http-streams.adb:47:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t37 = add i32 0, 1
  %t38 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t37, %t38
  br i1 %Index.range.null, label %L145, label %L142, !prof !5  ; -> loop.exit / loop.init
L142:
  store i32 %t37, ptr %index_s12667
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L143
L143:
  %t41 = load i32, ptr %index_s12667
  ; [sparrow-http-streams.adb:48:13]
  ; IF statement
  ; -- evaluate condition
  %t42 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data = extractvalue {ptr, ptr} %t42, 0
  %a.bounds = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.47
  %t49 = load i32, ptr %index_s12667, !range !9
  %a.last = sext i32 %t49 to i64
  %t51 = sext i32 %a1.first to i64
  %t52 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t51  ; index - first
  %t54 = sub i64 %t52, %t51
  %t55 = add i64 %t54, 1
  %t56 = icmp slt i64 %t55, 1
  %index.room = select i1 %t56, i64 0, i64 %t55  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L147, label %L148, !prof !0
L147:
  br label %L149
L149:
  %t59 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t59)  ; index check failed
  unreachable
L148:
  %t60 = sext i32 %t49 to i64
  %t61 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t60, %t61  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t65 = call i1 @_ada_eq_Connection_Id_468(ptr %a.elt.addr, ptr %member_s12665)
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L150, label %L151  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L150:
  ; [sparrow-http-streams.adb:49:16]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %added_s12666  ; assignment
  ; [sparrow-http-streams.adb:50:16]
  ; RETURN from Add
  ret void
L151:
  br label %L146
  ; -- END IF
L146:
  br label %L144
L144:
  %Index.at.last = icmp eq i32 %t41, %t38
  br i1 %Index.at.last, label %L145, label %L152  ; -> loop.exit / loop.inc
L152:
  %t71 = add nsw i32 %t41, 1
  store i32 %t71, ptr %index_s12667
  br label %L143
L145:
  ; [sparrow-http-streams.adb:53:10]
  ; ASSIGN Added :=
  %t72 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t73 = load i32, ptr %sparrow__http__streams__member_list__capacity_s12647
  %t74 = icmp slt i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t75, ptr %added_s12666  ; assignment
  ; [sparrow-http-streams.adb:54:10]
  ; IF statement
  ; -- evaluate condition
  %t77 = load i8, ptr %added_s12666, !range !8
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L154, label %L155  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L154:
  ; [sparrow-http-streams.adb:55:13]
  ; ASSIGN Total :=
  %t79 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t80 = add i32 0, 1
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L156, label %L157, !prof !0
L156:
  br label %L149  ; arithmetic overflow
L157:
  %t88 = icmp sge i32 %t83, 0
  %t89 = icmp sle i32 %t83, 2147483647
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L159, label %L158, !prof !1
L158:
  br label %L149  ; bound check
L159:
  store i32 %t83, ptr %sparrow__http__streams__member_list__total_s0  ; assignment
  ; [sparrow-http-streams.adb:56:13]
  ; ASSIGN indexed/slice :=
  %t91 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data.92 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %a.last.99 = sext i32 %t98 to i64
  %t100 = sext i32 %a1.first.95 to i64
  %t101 = sext i32 %a1.last.97 to i64
  %index.offset.102 = sub i64 %a.last.99, %t100  ; index - first
  %t103 = sub i64 %t101, %t100
  %t104 = add i64 %t103, 1
  %t105 = icmp slt i64 %t104, 1
  %index.room.106 = select i1 %t105, i64 0, i64 %t104  ; the elements
  %index.outside.107 = icmp uge i64 %index.offset.102, %index.room.106
  br i1 %index.outside.107, label %L160, label %L161, !prof !0
L160:
  br label %L149  ; index check failed
L161:
  %t108 = sext i32 %t98 to i64
  %t109 = sext i32 %a1.first.95 to i64
  %elt.offset.110 = sub nsw i64 %t108, %t109  ; index - A'FIRST
  %a.elt.addr.111 = getelementptr inbounds [16 x i8], ptr %a.data.92, i64 %elt.offset.110  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.111, ptr %member_s12665, i64 16, i1 false)
  br label %L153
L155:
  br label %L153
  ; -- END IF
L153:
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [sparrow-http-streams.adb:60:7]
; ============================================================
define void @sparrow__http__streams__member_list__remove_s3100738348(ptr %__po, ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12669 = alloca i32  ; loop parameter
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
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__streams__member_list__capacity_s12647 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__http__streams__member_list__capacity_s12647
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__http__streams__member_list__items_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__http__streams__member_list__items_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = mul i64 %t30, 16  ; * element size
  %t32 = add i64 %t20, %t31
  %t33 = getelementptr i8, ptr %__po, i64 %t32  ; placed field
  %sparrow__http__streams__member_list__total_s0 = getelementptr i8, ptr %t33, i64 0  ; protected component, placed by the discriminants
  %member_s12668 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:61:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t34 = add i32 0, 1
  %t35 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t34, %t35
  br i1 %Index.range.null, label %L167, label %L164, !prof !5  ; -> loop.exit / loop.init
L164:
  store i32 %t34, ptr %index_s12669
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L165
L165:
  %t38 = load i32, ptr %index_s12669
  ; [sparrow-http-streams.adb:62:13]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.44
  %t46 = load i32, ptr %index_s12669, !range !9
  %a.last = sext i32 %t46 to i64
  %t48 = sext i32 %a1.first to i64
  %t49 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t48  ; index - first
  %t51 = sub i64 %t49, %t48
  %t52 = add i64 %t51, 1
  %t53 = icmp slt i64 %t52, 1
  %index.room = select i1 %t53, i64 0, i64 %t52  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L169, label %L170, !prof !0
L169:
  br label %L171
L171:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; index check failed
  unreachable
L170:
  %t57 = sext i32 %t46 to i64
  %t58 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t57, %t58  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t62 = call i1 @_ada_eq_Connection_Id_468(ptr %a.elt.addr, ptr %member_s12668)
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L172, label %L173  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L172:
  ; [sparrow-http-streams.adb:63:16]
  ; ASSIGN indexed/slice :=
  %t65 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data.66 = extractvalue {ptr, ptr} %t65, 0
  %a.bounds.67 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = load i32, ptr %index_s12669, !range !9
  %a.last.73 = sext i32 %t72 to i64
  %t74 = sext i32 %a1.first.69 to i64
  %t75 = sext i32 %a1.last.71 to i64
  %index.offset.76 = sub i64 %a.last.73, %t74  ; index - first
  %t77 = sub i64 %t75, %t74
  %t78 = add i64 %t77, 1
  %t79 = icmp slt i64 %t78, 1
  %index.room.80 = select i1 %t79, i64 0, i64 %t78  ; the elements
  %index.outside.81 = icmp uge i64 %index.offset.76, %index.room.80
  br i1 %index.outside.81, label %L174, label %L175, !prof !0
L174:
  br label %L171  ; index check failed
L175:
  %t82 = sext i32 %t72 to i64
  %t83 = sext i32 %a1.first.69 to i64
  %elt.offset.84 = sub nsw i64 %t82, %t83  ; index - A'FIRST
  %a.elt.addr.85 = getelementptr inbounds [16 x i8], ptr %a.data.66, i64 %elt.offset.84  ; &A (I) (composite component)
  ; apply Items (symbol)
  %t86 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data.87 = extractvalue {ptr, ptr} %t86, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %a.last.94 = sext i32 %t93 to i64
  %t95 = sext i32 %a1.first.90 to i64
  %t96 = sext i32 %a1.last.92 to i64
  %index.offset.97 = sub i64 %a.last.94, %t95  ; index - first
  %t98 = sub i64 %t96, %t95
  %t99 = add i64 %t98, 1
  %t100 = icmp slt i64 %t99, 1
  %index.room.101 = select i1 %t100, i64 0, i64 %t99  ; the elements
  %index.outside.102 = icmp uge i64 %index.offset.97, %index.room.101
  br i1 %index.outside.102, label %L176, label %L177, !prof !0
L176:
  br label %L171  ; index check failed
L177:
  %t103 = sext i32 %t93 to i64
  %t104 = sext i32 %a1.first.90 to i64
  %elt.offset.105 = sub nsw i64 %t103, %t104  ; index - A'FIRST
  %a.elt.addr.106 = getelementptr inbounds [16 x i8], ptr %a.data.87, i64 %elt.offset.105  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.85, ptr %a.elt.addr.106, i64 16, i1 false)
  ; [sparrow-http-streams.adb:64:16]
  ; ASSIGN Total :=
  %t108 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t109 = add i32 0, 1
  %t111 = sub nsw i32 %t108, %t109  ; wrapping here is erroneous or impossible
  %t115 = icmp sge i32 %t111, 0
  %t116 = icmp sle i32 %t111, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L179, label %L178, !prof !1
L178:
  br label %L171  ; bound check
L179:
  store i32 %t111, ptr %sparrow__http__streams__member_list__total_s0  ; assignment
  ; [sparrow-http-streams.adb:65:16]
  ; RETURN from Remove
  ret void
L173:
  br label %L168
  ; -- END IF
L168:
  br label %L166
L166:
  %Index.at.last = icmp eq i32 %t38, %t35
  br i1 %Index.at.last, label %L167, label %L180  ; -> loop.exit / loop.inc
L180:
  %t119 = add nsw i32 %t38, 1
  store i32 %t119, ptr %index_s12669
  br label %L165
L167:
  ret void
}


; ============================================================
; PROCEDURE Prune
  ; [sparrow-http-streams.adb:70:7]
; ============================================================
define void @sparrow__http__streams__member_list__prune_s3825267641(ptr %__po) {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12670 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L182, label %L181, !prof !1  ; stack extent probe
L181:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L182
L182:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__streams__member_list__capacity_s12647 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__http__streams__member_list__capacity_s12647
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__http__streams__member_list__items_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__http__streams__member_list__items_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = mul i64 %t30, 16  ; * element size
  %t32 = add i64 %t20, %t31
  %t33 = getelementptr i8, ptr %__po, i64 %t32  ; placed field
  %sparrow__http__streams__member_list__total_s0 = getelementptr i8, ptr %t33, i64 0  ; protected component, placed by the discriminants
  ; [sparrow-http-streams.adb:71:10]
  ; VAR Index : i32
  %t34 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t34, ptr %index_s12670
  ; [sparrow-http-streams.adb:73:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L183
  ; -- loop header (L183)
L183:
  ; -- WHILE condition
  %t36 = load i32, ptr %index_s12670, !range !10
  %t37 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t38 = icmp sle i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L184, label %L185  ; WHILE cond -> body/exit
  ; -- loop body (L184)
L184:
  ; [sparrow-http-streams.adb:74:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Live (function)
  ; apply Items (symbol)
  %t41 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data = extractvalue {ptr, ptr} %t41, 0
  %a.bounds = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.46
  %t48 = load i32, ptr %index_s12670, !range !10
  %a.last = sext i32 %t48 to i64
  %t50 = sext i32 %a1.first to i64
  %t51 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t50  ; index - first
  %t53 = sub i64 %t51, %t50
  %t54 = add i64 %t53, 1
  %t55 = icmp slt i64 %t54, 1
  %index.room = select i1 %t55, i64 0, i64 %t54  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L187, label %L188, !prof !0
L187:
  br label %L189
L189:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t58)  ; index check failed
  unreachable
L188:
  %t59 = sext i32 %t48 to i64
  %t60 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t59, %t60  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t63 = call i8 @sparrow__http__delivery__is_live_s3565073231(ptr %a.elt.addr)
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L190, label %L191  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L190:
  ; [sparrow-http-streams.adb:75:16]
  ; ASSIGN Index :=
  %t65 = load i32, ptr %index_s12670, !range !10
  %t66 = add i32 0, 1
  %t68 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t65, i32 %t66)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L192, label %L193, !prof !0
L192:
  br label %L189  ; arithmetic overflow
L193:
  %t74 = icmp sge i32 %t69, 1
  %t75 = icmp sle i32 %t69, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L195, label %L194, !prof !1
L194:
  br label %L189  ; bound check
L195:
  store i32 %t69, ptr %index_s12670  ; assignment
  br label %L186
L191:
  ; -- ELSE branch
  ; [sparrow-http-streams.adb:77:16]
  ; ASSIGN indexed/slice :=
  %t77 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data.78 = extractvalue {ptr, ptr} %t77, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %t84 = load i32, ptr %index_s12670, !range !10
  %a.last.85 = sext i32 %t84 to i64
  %t86 = sext i32 %a1.first.81 to i64
  %t87 = sext i32 %a1.last.83 to i64
  %index.offset.88 = sub i64 %a.last.85, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room.92 = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside.93 = icmp uge i64 %index.offset.88, %index.room.92
  br i1 %index.outside.93, label %L196, label %L197, !prof !0
L196:
  br label %L189  ; index check failed
L197:
  %t94 = sext i32 %t84 to i64
  %t95 = sext i32 %a1.first.81 to i64
  %elt.offset.96 = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr.97 = getelementptr inbounds [16 x i8], ptr %a.data.78, i64 %elt.offset.96  ; &A (I) (composite component)
  ; apply Items (symbol)
  %t98 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data.99 = extractvalue {ptr, ptr} %t98, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t105 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %a.last.106 = sext i32 %t105 to i64
  %t107 = sext i32 %a1.first.102 to i64
  %t108 = sext i32 %a1.last.104 to i64
  %index.offset.109 = sub i64 %a.last.106, %t107  ; index - first
  %t110 = sub i64 %t108, %t107
  %t111 = add i64 %t110, 1
  %t112 = icmp slt i64 %t111, 1
  %index.room.113 = select i1 %t112, i64 0, i64 %t111  ; the elements
  %index.outside.114 = icmp uge i64 %index.offset.109, %index.room.113
  br i1 %index.outside.114, label %L198, label %L199, !prof !0
L198:
  br label %L189  ; index check failed
L199:
  %t115 = sext i32 %t105 to i64
  %t116 = sext i32 %a1.first.102 to i64
  %elt.offset.117 = sub nsw i64 %t115, %t116  ; index - A'FIRST
  %a.elt.addr.118 = getelementptr inbounds [16 x i8], ptr %a.data.99, i64 %elt.offset.117  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.97, ptr %a.elt.addr.118, i64 16, i1 false)
  ; [sparrow-http-streams.adb:78:16]
  ; ASSIGN Total :=
  %t120 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t121 = add i32 0, 1
  %t123 = sub nsw i32 %t120, %t121  ; wrapping here is erroneous or impossible
  %t127 = icmp sge i32 %t123, 0
  %t128 = icmp sle i32 %t123, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L201, label %L200, !prof !1
L200:
  br label %L189  ; bound check
L201:
  store i32 %t123, ptr %sparrow__http__streams__member_list__total_s0  ; assignment
  br label %L186
  ; -- END IF
L186:
  ; -- back to loop header
  br label %L183
  ; -- END LOOP (L185)
L185:
  ret void
}


; ============================================================
; FUNCTION Members
  ; [sparrow-http-streams.adb:83:7]
; ============================================================
define {ptr, ptr} @sparrow__http__streams__member_list__members_s3958849085(ptr %__po) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.55 = alloca [2 x i32]  ; bounds for 1 dims
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__http__streams__member_list__capacity_s12647 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t7 = getelementptr i8, ptr %__po, i64 52
  %t9 = load i32, ptr %sparrow__http__streams__member_list__capacity_s12647
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %sparrow__http__streams__member_list__items_s0 = alloca {ptr, ptr}  ; protected component, described where it lies
  store {ptr, ptr} %fat, ptr   %sparrow__http__streams__member_list__items_s0
  %t15 = getelementptr i8, ptr %__po, i64 48
  %t16 = load i32, ptr %t15  ; instance discriminant
  %t17 = sext i32 %t16 to i64
  %t20 = add i64 48, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t17 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = mul i64 %t30, 16  ; * element size
  %t32 = add i64 %t20, %t31
  %t33 = getelementptr i8, ptr %__po, i64 %t32  ; placed field
  %sparrow__http__streams__member_list__total_s0 = getelementptr i8, ptr %t33, i64 0  ; protected component, placed by the discriminants
  ; [sparrow-http-streams.adb:83:54]
  ; RETURN from Members
  ; apply Items (symbol)
  %t34 = load {ptr, ptr}, ptr %sparrow__http__streams__member_list__items_s0
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.39
  %t41 = add i32 0, 1
  %t42 = load i32, ptr %sparrow__http__streams__member_list__total_s0
  %t43 = icmp slt i32 %t41, %a1.first
  %t44 = icmp sgt i32 %t41, %a1.last
  %t45 = or i1 %t43, %t44
  %t46 = icmp slt i32 %t42, %a1.first
  %t47 = or i1 %t45, %t46
  %t48 = icmp sgt i32 %t42, %a1.last
  %t49 = or i1 %t47, %t48
  %t50 = icmp sle i32 %t41, %t42
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L204, label %L205, !prof !0
L204:
  br label %L206
L206:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t52)  ; slice bound outside array
  unreachable
L205:
  %t53 = sub i32 %t41, %a1.first
  %slice.data = getelementptr inbounds [16 x i8], ptr %a.data, i32 %t53  ; &A (slice'FIRST)
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 0
  store i32 %t41, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot.55, i32 1
  store i32 %t42, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.slot.55, 1
  %a.data.60 = extractvalue {ptr, ptr} %fat.59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = sext i32 %a1.first.63 to i64
  %t67 = sext i32 %a1.last.65 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = mul i64 %t71, 16
  %a.block.bytes = add i64 %t72, 8  ; bounds and elements together
  %a.bounds.74 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.75 = getelementptr i8, ptr %a.bounds.74, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.74, ptr %a.bounds.61, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.75, ptr %a.data.60, i64 %t72, i1 false)
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %a.data.75, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr %a.bounds.74, 1
  ret {ptr, ptr} %fat.77
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-http-streams.adb:87:4]
; ============================================================
define void @sparrow__http__streams__add_s3832205082(ptr nonnull noalias nocapture %p0, ptr nonnull readonly dereferenceable(16) %p1, ptr nonnull noalias dereferenceable(1) %p2) personality ptr @__ada_personality {
entry:
  %t7 = alloca i8  ; copy-in/copy-out temp
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L208, label %L207, !prof !1  ; stack extent probe
L207:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L208
L208:
  %this_s12671 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %member_s12672 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %added_s12673 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:88:7]
  ; CALL Add
  ; apply Add (procedure)
  %t8 = load i8, ptr %added_s12673
  store i8 %t8, ptr %t7  ; copy-in
  %t9 = load i1, ptr @sparrow__http__streams__member_list__add_s4189535001.elab  ; access-before-elaboration flag of Add
  br i1 %t9, label %L210, label %L209, !prof !1
L209:
  br label %L211
L211:
  %t10 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t10)  ; subprogram body not yet elaborated
  unreachable
L210:
  %t12 = getelementptr i8, ptr %this_s12671, i64 8  ; field
  %t13 = add i32 1, 0  ; static level of the master in hand
  %t14 = getelementptr i8, ptr %t12, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t12)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L213
L215:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L214
L213:
  invoke void @sparrow__http__streams__member_list__add_s4189535001(ptr %t12, ptr %member_s12672, ptr %t7)
          to label %L217 unwind label %L216
L217:
  %t18 = load i8, ptr %t7  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 1
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L219, label %L218, !prof !1
L218:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; bound check
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L215
L219:
  store i8 %t18, ptr %added_s12673  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr %t12)
  br label %L212
L216:
  %t28 = landingpad { ptr, i32 }
          cleanup
  br label %L215
L214:
  call void @__ada_prot_unlock(ptr %t12)
  call void @__ada_reraise()
  unreachable
L212:
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-http-streams.adb:91:4]
; ============================================================
define void @sparrow__http__streams__add_s2742914731(ptr nonnull noalias nocapture %p0, ptr nonnull readonly dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %added_s12676 = alloca i8, align 4
  %t7 = alloca i8  ; copy-in/copy-out temp
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L221, label %L220, !prof !1  ; stack extent probe
L220:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L221
L221:
  %this_s12674 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %member_s12675 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:92:7]
  ; VAR Added : i8
  ; [sparrow-http-streams.adb:94:7]
  ; CALL Add
  ; apply Add (procedure)
  %t8 = load i8, ptr %added_s12676
  store i8 %t8, ptr %t7  ; copy-in
  %t9 = load i1, ptr @sparrow__http__streams__member_list__add_s4189535001.elab  ; access-before-elaboration flag of Add
  br i1 %t9, label %L223, label %L222, !prof !1
L222:
  br label %L224
L224:
  %t10 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t10)  ; subprogram body not yet elaborated
  unreachable
L223:
  %t12 = getelementptr i8, ptr %this_s12674, i64 8  ; field
  %t13 = add i32 1, 0  ; static level of the master in hand
  %t14 = getelementptr i8, ptr %t12, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t12)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L226
L228:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L227
L226:
  invoke void @sparrow__http__streams__member_list__add_s4189535001(ptr %t12, ptr %member_s12675, ptr %t7)
          to label %L230 unwind label %L229
L230:
  %t18 = load i8, ptr %t7  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 1
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L232, label %L231, !prof !1
L231:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; bound check
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L228
L232:
  store i8 %t18, ptr %added_s12676  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr %t12)
  br label %L225
L229:
  %t28 = landingpad { ptr, i32 }
          cleanup
  br label %L228
L227:
  call void @__ada_prot_unlock(ptr %t12)
  call void @__ada_reraise()
  unreachable
L225:
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [sparrow-http-streams.adb:97:4]
; ============================================================
define void @sparrow__http__streams__remove_s2742914731(ptr nonnull noalias nocapture %p0, ptr nonnull readonly dereferenceable(16) %p1) personality ptr @__ada_personality {
entry:
  %t13 = alloca ptr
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
  %this_s12677 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %member_s12678 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-streams.adb:98:7]
  ; CALL Remove
  ; apply Remove (procedure)
  %t6 = load i1, ptr @sparrow__http__streams__member_list__remove_s3100738348.elab  ; access-before-elaboration flag of Remove
  br i1 %t6, label %L236, label %L235, !prof !1
L235:
  br label %L237
L237:
  %t7 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t7)  ; subprogram body not yet elaborated
  unreachable
L236:
  %t9 = getelementptr i8, ptr %this_s12677, i64 8  ; field
  %t10 = add i32 1, 0  ; static level of the master in hand
  %t11 = getelementptr i8, ptr %t9, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t10, ptr %t11 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t9)
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L239
L241:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L240
L239:
  invoke void @sparrow__http__streams__member_list__remove_s3100738348(ptr %t9, ptr %member_s12678)
          to label %L243 unwind label %L242
L243:
  call void @__ada_prot_unlock(ptr %t9)
  br label %L238
L242:
  %t15 = landingpad { ptr, i32 }
          cleanup
  br label %L241
L240:
  call void @__ada_prot_unlock(ptr %t9)
  call void @__ada_reraise()
  unreachable
L238:
  ret void
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-http-streams.adb:102:4]
; ============================================================
define void @sparrow__http__streams__send_s3371722426(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %text_s12680 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t14 = alloca ptr
  %member__component_s12681 = alloca ptr  ; the component this iteration names
  %t17 = alloca i64  ; which component the iteration is at
  %ss.mark.18 = alloca { ptr, i64, i64 }
  %t26 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L245, label %L244, !prof !1  ; stack extent probe
L244:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L245
L245:
  %this_s12679 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12680
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-streams.adb:103:7]
  ; CALL Prune
  ; apply Prune (procedure)
  %t7 = load i1, ptr @sparrow__http__streams__member_list__prune_s3825267641.elab  ; access-before-elaboration flag of Prune
  br i1 %t7, label %L247, label %L246, !prof !1
L246:
  br label %L248
L248:
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; subprogram body not yet elaborated
  unreachable
L247:
  %t10 = getelementptr i8, ptr %this_s12679, i64 8  ; field
  %t11 = add i32 1, 0  ; static level of the master in hand
  %t12 = getelementptr i8, ptr %t10, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t11, ptr %t12 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t10)
  %t13 = call ptr @__ada_master_current()
  store ptr %t13, ptr %t14
  br label %L250
L252:
  %t15 = load ptr, ptr %t14
  call void @__ada_master_unwind(ptr %t15)
  br label %L251
L250:
  invoke void @sparrow__http__streams__member_list__prune_s3825267641(ptr %t10)
          to label %L254 unwind label %L253
L254:
  call void @__ada_prot_unlock(ptr %t10)
  br label %L249
L253:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L252
L251:
  call void @__ada_prot_unlock(ptr %t10)
  call void @__ada_reraise()
  unreachable
L249:
  ; [sparrow-http-streams.adb:104:7]
  ; FOR Member OF  ... LOOP
  ; -- where the component Member names lives
  %ss.mark.entry.19 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.19, ptr %ss.mark.18
  ; -- the array, evaluated once
  %t20 = load i1, ptr @sparrow__http__streams__member_list__members_s3958849085.elab  ; access-before-elaboration flag of Members
  br i1 %t20, label %L256, label %L255, !prof !1
L255:
  br label %L248  ; subprogram body not yet elaborated
L256:
  %t22 = getelementptr i8, ptr %this_s12679, i64 8  ; field
  %t23 = add i32 1, 0  ; static level of the master in hand
  %t24 = getelementptr i8, ptr %t22, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t23, ptr %t24 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr %t22)
  %t25 = call ptr @__ada_master_current()
  store ptr %t25, ptr %t26
  br label %L258
L260:
  %t27 = load ptr, ptr %t26
  call void @__ada_master_unwind(ptr %t27)
  br label %L259
L258:
  %t28 = invoke {ptr, ptr} @sparrow__http__streams__member_list__members_s3958849085(ptr %t22)
          to label %L262 unwind label %L261
L262:
  call void @__ada_prot_unlock_shared(ptr %t22)
  br label %L257
L261:
  %t29 = landingpad { ptr, i32 }
          cleanup
  br label %L260
L259:
  call void @__ada_prot_unlock_shared(ptr %t22)
  call void @__ada_reraise()
  unreachable
L257:
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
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
  %Member.last = sub i64 %t41, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Member.none = icmp sle i64 %t41, 0
  br i1 %Member.none, label %L266, label %L263, !prof !5  ; -> loop.exit / loop.init
L263:
  store i64 0, ptr %t17
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L264
L264:
  %t46 = load i64, ptr %t17
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %t46  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %member__component_s12681  ; the component this iteration names
  ; [sparrow-http-streams.adb:105:10]
  ; CALL Send
  ; apply Send (procedure)
  %t48 = load ptr, ptr %member__component_s12681  ; renamed address
  %t49 = load {ptr, ptr}, ptr %text_s12680
  call void @sparrow__http__streams__send_s4037670866(ptr %t48, {ptr, ptr} %t49)
  br label %L265
L265:
  %t50 = icmp eq i64 %t46, %Member.last
  br i1 %t50, label %L266, label %L267  ; -> loop.exit / loop.inc
L267:
  %t51 = add nsw i64 %t46, 1
  store i64 %t51, ptr %t17
  br label %L264
L266:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.18
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.53 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.53)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send_Bytes
  ; [sparrow-http-streams.adb:109:4]
; ============================================================
define void @sparrow__http__streams__send_bytes_s4245842320(ptr nonnull noalias nocapture %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %data_s12684 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t14 = alloca ptr
  %member__component_s12685 = alloca ptr  ; the component this iteration names
  %t17 = alloca i64  ; which component the iteration is at
  %ss.mark.18 = alloca { ptr, i64, i64 }
  %t26 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L269, label %L268, !prof !1  ; stack extent probe
L268:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L269
L269:
  %this_s12683 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12684
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-streams.adb:110:7]
  ; CALL Prune
  ; apply Prune (procedure)
  %t7 = load i1, ptr @sparrow__http__streams__member_list__prune_s3825267641.elab  ; access-before-elaboration flag of Prune
  br i1 %t7, label %L271, label %L270, !prof !1
L270:
  br label %L272
L272:
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; subprogram body not yet elaborated
  unreachable
L271:
  %t10 = getelementptr i8, ptr %this_s12683, i64 8  ; field
  %t11 = add i32 1, 0  ; static level of the master in hand
  %t12 = getelementptr i8, ptr %t10, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t11, ptr %t12 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr %t10)
  %t13 = call ptr @__ada_master_current()
  store ptr %t13, ptr %t14
  br label %L274
L276:
  %t15 = load ptr, ptr %t14
  call void @__ada_master_unwind(ptr %t15)
  br label %L275
L274:
  invoke void @sparrow__http__streams__member_list__prune_s3825267641(ptr %t10)
          to label %L278 unwind label %L277
L278:
  call void @__ada_prot_unlock(ptr %t10)
  br label %L273
L277:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L276
L275:
  call void @__ada_prot_unlock(ptr %t10)
  call void @__ada_reraise()
  unreachable
L273:
  ; [sparrow-http-streams.adb:111:7]
  ; FOR Member OF  ... LOOP
  ; -- where the component Member names lives
  %ss.mark.entry.19 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.19, ptr %ss.mark.18
  ; -- the array, evaluated once
  %t20 = load i1, ptr @sparrow__http__streams__member_list__members_s3958849085.elab  ; access-before-elaboration flag of Members
  br i1 %t20, label %L280, label %L279, !prof !1
L279:
  br label %L272  ; subprogram body not yet elaborated
L280:
  %t22 = getelementptr i8, ptr %this_s12683, i64 8  ; field
  %t23 = add i32 1, 0  ; static level of the master in hand
  %t24 = getelementptr i8, ptr %t22, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t23, ptr %t24 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr %t22)
  %t25 = call ptr @__ada_master_current()
  store ptr %t25, ptr %t26
  br label %L282
L284:
  %t27 = load ptr, ptr %t26
  call void @__ada_master_unwind(ptr %t27)
  br label %L283
L282:
  %t28 = invoke {ptr, ptr} @sparrow__http__streams__member_list__members_s3958849085(ptr %t22)
          to label %L286 unwind label %L285
L286:
  call void @__ada_prot_unlock_shared(ptr %t22)
  br label %L281
L285:
  %t29 = landingpad { ptr, i32 }
          cleanup
  br label %L284
L283:
  call void @__ada_prot_unlock_shared(ptr %t22)
  call void @__ada_reraise()
  unreachable
L281:
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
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
  %Member.last = sub i64 %t41, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Member.none = icmp sle i64 %t41, 0
  br i1 %Member.none, label %L290, label %L287, !prof !5  ; -> loop.exit / loop.init
L287:
  store i64 0, ptr %t17
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L288
L288:
  %t46 = load i64, ptr %t17
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %t46  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %member__component_s12685  ; the component this iteration names
  ; [sparrow-http-streams.adb:112:10]
  ; CALL Send_Bytes
  ; apply Send_Bytes (procedure)
  %t48 = load ptr, ptr %member__component_s12685  ; renamed address
  %t49 = load {ptr, ptr}, ptr %data_s12684
  call void @sparrow__http__streams__send_bytes_s2175346872(ptr %t48, {ptr, ptr} %t49)
  br label %L289
L289:
  %t50 = icmp eq i64 %t46, %Member.last
  br i1 %t50, label %L290, label %L291  ; -> loop.exit / loop.inc
L291:
  %t51 = add nsw i64 %t46, 1
  store i64 %t51, ptr %t17
  br label %L288
L290:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.18
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.53 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.53)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Count
  ; [sparrow-http-streams.adb:116:4]
; ============================================================
define i32 @sparrow__http__streams__count_s2995968945(ptr nonnull readonly nocapture %p0) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %open_s12688 = alloca i32
  %member__component_s12689 = alloca ptr  ; the component this iteration names
  %t8 = alloca i64  ; which component the iteration is at
  %ss.mark.9 = alloca { ptr, i64, i64 }
  %t18 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L293, label %L292, !prof !1  ; stack extent probe
L292:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L293
L293:
  %this_s12687 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-streams.adb:117:7]
  ; VAR Open : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %open_s12688
  ; [sparrow-http-streams.adb:119:7]
  ; FOR Member OF  ... LOOP
  ; -- where the component Member names lives
  %ss.mark.entry.10 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.10, ptr %ss.mark.9
  ; -- the array, evaluated once
  %t11 = load i1, ptr @sparrow__http__streams__member_list__members_s3958849085.elab  ; access-before-elaboration flag of Members
  br i1 %t11, label %L295, label %L294, !prof !1
L294:
  br label %L296
L296:
  %t12 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t12)  ; subprogram body not yet elaborated
  unreachable
L295:
  %t14 = getelementptr i8, ptr %this_s12687, i64 8  ; field
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = getelementptr i8, ptr %t14, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t15, ptr %t16 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr %t14)
  %t17 = call ptr @__ada_master_current()
  store ptr %t17, ptr %t18
  br label %L298
L300:
  %t19 = load ptr, ptr %t18
  call void @__ada_master_unwind(ptr %t19)
  br label %L299
L298:
  %t20 = invoke {ptr, ptr} @sparrow__http__streams__member_list__members_s3958849085(ptr %t14)
          to label %L302 unwind label %L301
L302:
  call void @__ada_prot_unlock_shared(ptr %t14)
  br label %L297
L301:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L300
L299:
  call void @__ada_prot_unlock_shared(ptr %t14)
  call void @__ada_reraise()
  unreachable
L297:
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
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
  %Member.last = sub i64 %t33, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Member.none = icmp sle i64 %t33, 0
  br i1 %Member.none, label %L306, label %L303, !prof !5  ; -> loop.exit / loop.init
L303:
  store i64 0, ptr %t8
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L304
L304:
  %t38 = load i64, ptr %t8
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %a.data, i64 %t38  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %member__component_s12689  ; the component this iteration names
  ; [sparrow-http-streams.adb:120:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Live (function)
  %t40 = load ptr, ptr %member__component_s12689  ; renamed address
  %t41 = call i8 @sparrow__http__delivery__is_live_s3565073231(ptr %t40)
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L308, label %L309  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L308:
  ; [sparrow-http-streams.adb:121:13]
  ; ASSIGN Open :=
  %t43 = load i32, ptr %open_s12688, !range !9
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L310, label %L311, !prof !0
L310:
  br label %L312
L312:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; arithmetic overflow
  unreachable
L311:
  %t53 = icmp sge i32 %t47, 0
  %t54 = icmp sle i32 %t47, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L314, label %L313, !prof !1
L313:
  br label %L312  ; bound check
L314:
  store i32 %t47, ptr %open_s12688  ; assignment
  br label %L307
L309:
  br label %L307
  ; -- END IF
L307:
  br label %L305
L305:
  %t56 = icmp eq i64 %t38, %Member.last
  br i1 %t56, label %L306, label %L315  ; -> loop.exit / loop.inc
L315:
  %t57 = add nsw i64 %t38, 1
  store i64 %t57, ptr %t8
  br label %L304
L306:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-http-streams.adb:124:7]
  ; RETURN from Count
  %t59 = load i32, ptr %open_s12688, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held.60 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.60)  ; leaving every secondary stack master
  ret i32 %t59
}


; Package body elaboration
define void @sparrow__http__streams___elab() {
entry:
  %t8 = icmp sge i32 1, 1
  %t9 = icmp sle i32 1, 2147483647
  %t10 = and i1 %t8, %t9
  br i1 %t10, label %L319, label %L318, !prof !1
L318:
  br label %L320
L320:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; bound check
  unreachable
L319:
  store i1 true, ptr @sparrow__http__streams__send_s4037670866.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__http__streams__send_bytes_s2175346872.elab  ; Send_Bytes body elaborated
  store i1 true, ptr @sparrow__http__streams__close_s3100738348.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__http__streams__is_open_s3565073231.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__http__streams__member_list__add_s4189535001.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__http__streams__member_list__remove_s3100738348.elab  ; Remove body elaborated
  store i1 true, ptr @sparrow__http__streams__member_list__prune_s3825267641.elab  ; Prune body elaborated
  store i1 true, ptr @sparrow__http__streams__member_list__members_s3958849085.elab  ; Members body elaborated
  store i1 true, ptr @sparrow__http__streams__add_s3832205082.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__http__streams__add_s2742914731.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__http__streams__remove_s2742914731.elab  ; Remove body elaborated
  store i1 true, ptr @sparrow__http__streams__send_s3371722426.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__http__streams__send_bytes_s4245842320.elab  ; Send_Bytes body elaborated
  store i1 true, ptr @sparrow__http__streams__count_s2995968945.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__http__streams.elab  ; Streams body elaborated
  ret void
}


; String constants
@sparrow__http__streams.elab = linkonce_odr global i1 false
@sparrow__http__streams__send_s4037670866.elab = linkonce_odr global i1 false
@sparrow__http__streams__send_bytes_s2175346872.elab = linkonce_odr global i1 false
@sparrow__http__streams__close_s3100738348.elab = linkonce_odr global i1 false
@sparrow__http__streams__is_open_s3565073231.elab = linkonce_odr global i1 false
@sparrow__http__streams__add_s3832205082.elab = linkonce_odr global i1 false
@sparrow__http__streams__add_s2742914731.elab = linkonce_odr global i1 false
@sparrow__http__streams__remove_s2742914731.elab = linkonce_odr global i1 false
@sparrow__http__streams__send_s3371722426.elab = linkonce_odr global i1 false
@sparrow__http__streams__send_bytes_s4245842320.elab = linkonce_odr global i1 false
@sparrow__http__streams__count_s2995968945.elab = linkonce_odr global i1 false
@sparrow__http__streams__member_list__add_s4189535001.elab = linkonce_odr global i1 false
@sparrow__http__streams__member_list__remove_s3100738348.elab = linkonce_odr global i1 false
@sparrow__http__streams__member_list__prune_s3825267641.elab = linkonce_odr global i1 false
@sparrow__http__streams__member_list__members_s3958849085.elab = linkonce_odr global i1 false
@sparrow__http__streams__post_s2431499400.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__delivery__job_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__delivery__job_access
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L860, label %L859, !prof !1  ; stack extent probe
L859:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L860
L860:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L862, label %L861, !prof !1
L861:
  br label %L863
L863:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L862:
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
; Implicit equality for type Connection_Id
define internal i1 @_ada_eq_Connection_Id_468(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 16)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

@sparrow__http__no_trace = external global [133 x i8]  ; SEPARATE-boundary data
@sparrow__http__no_connection = external global [16 x i8]  ; SEPARATE-boundary data
!7 = !{i8 0, i8 6}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 3}
