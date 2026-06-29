let s:jobs = {}
let s:poll_timer = -1
let s:shutting_down = 0

function! s:key(session_id) abort
  return empty(a:session_id) ? '__default__' : a:session_id
endfunction

function! s:json(value) abort
  return exists('*json_encode') ? json_encode(a:value) : string(a:value)
endfunction

function! s:decode(line) abort
  if empty(a:line)
    return {}
  endif
  try
    return json_decode(a:line)
  catch
    return {}
  endtry
endfunction

function! s:write(channel, payload) abort
  if string(a:channel) ==# 'channel fail'
    return 0
  endif
  call ch_sendraw(a:channel, s:json(a:payload) . "\n")
  return 1
endfunction

function! s:mark_status(status, ...) abort
  call vibecoding#state#set_status(a:status, a:0 ? a:1 : '')
  call vibecoding#ui#refresh()
endfunction

function! s:store_rec(key, rec) abort
  let s:jobs[a:key] = a:rec
endfunction

function! s:stop_timer_if_idle() abort
  if s:poll_timer != -1 && empty(s:jobs)
    call timer_stop(s:poll_timer)
    let s:poll_timer = -1
  endif
endfunction

function! s:start_timer() abort
  if s:poll_timer != -1
    return
  endif
  let s:poll_timer = timer_start(100, function('s:poll_jobs'), {'repeat': -1})
endfunction

function! s:append_stream(rec, role, text) abort
  let l:text = substitute(a:text, '\r', '', 'g')
  if empty(l:text)
    return ''
  endif
  let l:msg_id = get(a:rec.stream_ids, a:role, '')
  if empty(l:msg_id)
    let l:extra = {'pending': 1, 'transport': 'acp'}
    if a:role ==# 'think'
      let l:extra.kind = 'think'
    endif
    let l:msg_id = vibecoding#state#append_message('assistant', '', l:extra)
    let a:rec.stream_ids[a:role] = l:msg_id
  endif
  call vibecoding#state#append_text(l:msg_id, l:text)
  return l:msg_id
endfunction

function! s:finish_stream(rec, role) abort
  let l:msg_id = get(a:rec.stream_ids, a:role, '')
  if !empty(l:msg_id)
    call vibecoding#state#update_message(l:msg_id, {'pending': 0})
    let a:rec.stream_ids[a:role] = ''
  endif
endfunction

function! s:finish_all_streams(rec) abort
  for l:role in keys(get(a:rec, 'stream_ids', {}))
    call s:finish_stream(a:rec, l:role)
  endfor
endfunction

function! s:tool_summary(payload) abort
  let l:title = get(a:payload, 'title', 'tool')
  let l:status = get(a:payload, 'status', '')
  let l:raw = get(a:payload, 'rawOutput', {})
  let l:result = ''
  if type(l:raw) == type({})
    if has_key(l:raw, 'content')
      let l:result = get(l:raw, 'content', '')
    endif
  endif
  if !empty(l:result) && strlen(l:result) > 200
    let l:result = strpart(l:result, 0, 200) . '...'
  endif
  let l:summary = l:title
  if !empty(l:status)
    let l:summary .= ': ' . l:status
  endif
  if !empty(l:result)
    let l:summary .= "\n" . l:result
  endif
  return l:summary
endfunction

function! s:tool_message(rec, tool_id, payload) abort
  let l:summary = s:tool_summary(a:payload)
  if !has_key(a:rec.tool_msgs, a:tool_id)
    let l:msg_id = vibecoding#state#append_message('tool', l:summary, {'pending': get(a:payload, 'status', '') ==# 'in_progress', 'transport': 'acp'})
    let a:rec.tool_msgs[a:tool_id] = l:msg_id
    return l:msg_id
  endif
  let l:msg_id = a:rec.tool_msgs[a:tool_id]
  call vibecoding#state#update_message(l:msg_id, {
        \ 'content': l:summary,
        \ 'pending': get(a:payload, 'status', '') ==# 'in_progress',
        \ })
  return l:msg_id
endfunction

function! s:choose_permission_option(options) abort
  if type(a:options) != type([]) || empty(a:options)
    return 'allow-once'
  endif
  for l:opt in a:options
    if get(l:opt, 'optionId', '') ==# 'allow-once'
      return 'allow-once'
    endif
  endfor
  return get(a:options[0], 'optionId', 'allow-once')
endfunction

function! s:respond_permission(channel, payload) abort
  let l:id = get(a:payload, 'id', '')
  if empty(l:id)
    return
  endif
  let l:params = get(a:payload, 'params', {})
  let l:options = get(l:params, 'options', [])
  let l:option_id = s:choose_permission_option(l:options)
  call s:write(a:channel, {
        \ 'jsonrpc': '2.0',
        \ 'id': l:id,
        \ 'result': {
        \   'outcome': {
        \     'outcome': 'selected',
        \     'optionId': l:option_id,
        \   },
        \ },
        \ })
endfunction

function! s:send_queued_prompt(key, rec) abort
  if !get(a:rec, 'initialized', 0)
    return
  endif
  if !get(a:rec, 'session_ready', 0)
    return
  endif
  if empty(get(a:rec, 'queued_prompt', {}))
    return
  endif
  if get(a:rec, 'active_prompt', '') !=# ''
    return
  endif

  let l:q = a:rec.queued_prompt
  let l:prompt_id = a:rec.key . '-prompt-' . a:rec.seq
  let a:rec.seq += 1
  let a:rec.pending[l:prompt_id] = {'kind': 'prompt'}
  let a:rec.active_prompt = l:prompt_id
  let a:rec.queued_prompt = {}
  let l:session = deepcopy(l:q.session)
  let l:session.remote_session_id = get(a:rec, 'remote_session_id', '')
  let l:target = vibecoding#acp#prompt_params(l:session, l:q.prompt, l:prompt_id)
  let a:rec.last_prompt_id = l:prompt_id
  call s:store_rec(a:key, a:rec)
  call s:write(a:rec.channel, vibecoding#acp#request(l:prompt_id, 'session/prompt', l:target))
endfunction

function! s:send_bootstrap(key, rec) abort
  if !get(a:rec, 'initialized', 0)
    return
  endif
  if get(a:rec, 'session_ready', 0)
    return
  endif

  if get(a:rec, 'bootstrap_kind', 'new') ==# 'load'
    if empty(get(a:rec, 'remote_session_id', ''))
      let a:rec.bootstrap_kind = 'new'
      call s:store_rec(a:key, a:rec)
      call s:send_bootstrap(a:key, a:rec)
      return
    endif
    let l:load_id = a:rec.key . '-load-' . a:rec.seq
    let a:rec.seq += 1
    let a:rec.pending[l:load_id] = {'kind': 'load'}
    let a:rec.ignore_updates = 1
    call s:store_rec(a:key, a:rec)
    call s:write(a:rec.channel, vibecoding#acp#request(l:load_id, 'session/load', {
          \ 'sessionId': a:rec.remote_session_id,
          \ 'cwd': a:rec.cwd,
          \ 'mcpServers': [],
          \ 'limit': 50,
          \ }))
    return
  endif

  let l:new_id = a:rec.key . '-new-' . a:rec.seq
  let a:rec.seq += 1
  let a:rec.pending[l:new_id] = {'kind': 'new'}
  call s:store_rec(a:key, a:rec)
  call s:write(a:rec.channel, vibecoding#acp#request(l:new_id, 'session/new', {
        \ 'cwd': a:rec.cwd,
        \ 'mcpServers': [],
        \ }))
endfunction

function! s:handle_update(key, rec, payload) abort
  if get(a:rec, 'ignore_updates', 0)
    return
  endif
  let l:params = get(a:payload, 'params', {})
  let l:session_id = get(l:params, 'sessionId', '')
  if !empty(get(a:rec, 'remote_session_id', '')) && !empty(l:session_id) && l:session_id !=# a:rec.remote_session_id
    return
  endif
  let l:update = get(l:params, 'update', {})
  let l:kind = get(l:update, 'sessionUpdate', '')
  if l:kind ==# 'agent_message_chunk'
    let l:text = get(get(l:update, 'content', {}), 'text', '')
    if !empty(l:text)
      call s:append_stream(a:rec, 'assistant', l:text)
      call vibecoding#ui#refresh()
    endif
  elseif l:kind ==# 'agent_thought_chunk'
    let l:text = get(get(l:update, 'content', {}), 'text', '')
    if !empty(l:text)
      call s:append_stream(a:rec, 'think', l:text)
      call vibecoding#ui#refresh()
    endif
  elseif l:kind ==# 'tool_call'
    let l:tool_id = get(l:update, 'toolCallId', '')
    if !empty(l:tool_id)
      call s:tool_message(a:rec, l:tool_id, {
            \ 'title': get(l:update, 'title', 'tool'),
            \ 'status': get(l:update, 'status', 'pending'),
            \ 'rawOutput': get(l:update, 'rawOutput', {}),
            \ })
    endif
    call vibecoding#ui#refresh()
  elseif l:kind ==# 'tool_call_update'
    let l:tool_id = get(l:update, 'toolCallId', '')
    if !empty(l:tool_id)
      call s:tool_message(a:rec, l:tool_id, {
            \ 'title': get(l:update, 'title', 'tool'),
            \ 'status': get(l:update, 'status', ''),
            \ 'rawOutput': get(l:update, 'rawOutput', {}),
            \ })
    endif
    call vibecoding#ui#refresh()
  endif
endfunction

function! s:handle_response(key, rec, payload) abort
  let l:id = get(a:payload, 'id', '')
  if empty(l:id) || !has_key(a:rec.pending, l:id)
    return
  endif

  let l:req = remove(a:rec.pending, l:id)
  if has_key(a:payload, 'error')
    let l:message = get(get(a:payload, 'error', {}), 'message', 'ACP error')
    if get(l:req, 'kind', '') ==# 'load' && l:message =~# 'not found'
      let a:rec.bootstrap_kind = 'new'
      let a:rec.ignore_updates = 0
      call s:store_rec(a:key, a:rec)
      call s:send_bootstrap(a:key, a:rec)
      return
    endif
    call s:mark_status('error', l:message)
    call s:finish_all_streams(a:rec)
    let a:rec.active_prompt = ''
    let a:rec.ignore_updates = 0
    call s:store_rec(a:key, a:rec)
    return
  endif

  let l:result = get(a:payload, 'result', {})
  if get(l:req, 'kind', '') ==# 'initialize'
    let a:rec.initialized = 1
    call s:mark_status('idle', '')
    call s:store_rec(a:key, a:rec)
    call s:send_bootstrap(a:key, a:rec)
    return
  elseif get(l:req, 'kind', '') ==# 'load'
    let a:rec.loaded = 1
    let a:rec.session_ready = 1
    let a:rec.ignore_updates = 0
    let a:rec.remote_session_ready = 1
    if empty(get(a:rec, 'remote_session_id', ''))
      let a:rec.remote_session_id = get(get(l:result, 'session', {}), 'sessionId', '')
    endif
    call vibecoding#state#set_remote_session_id(get(a:rec, 'remote_session_id', ''))
    call s:store_rec(a:key, a:rec)
    call s:send_queued_prompt(a:key, a:rec)
    return
  elseif get(l:req, 'kind', '') ==# 'new'
    let a:rec.loaded = 1
    let a:rec.session_ready = 1
    let a:rec.ignore_updates = 0
    let a:rec.remote_session_ready = 1
    let a:rec.remote_session_id = get(l:result, 'sessionId', '')
    call vibecoding#state#set_remote_session_id(a:rec.remote_session_id)
    call s:store_rec(a:key, a:rec)
    call s:send_queued_prompt(a:key, a:rec)
    return
  elseif get(l:req, 'kind', '') ==# 'prompt'
    call s:finish_all_streams(a:rec)
    let a:rec.active_prompt = ''
    let a:rec.last_stop_reason = get(l:result, 'stopReason', '')
    call s:mark_status('idle', '')
    call s:store_rec(a:key, a:rec)
    return
  endif
  call s:store_rec(a:key, a:rec)
endfunction

function! s:process_line(key, rec, channel, line) abort
  let l:payload = s:decode(a:line)
  if type(l:payload) != type({}) || empty(l:payload)
    return
  endif

  if has_key(l:payload, 'method') && has_key(l:payload, 'id')
    if get(l:payload, 'method', '') ==# 'session/request_permission'
      call s:respond_permission(a:channel, l:payload)
    endif
    return
  endif

  if has_key(l:payload, 'method') && get(l:payload, 'method', '') ==# 'session/update'
    call s:handle_update(a:key, a:rec, l:payload)
    call s:store_rec(a:key, a:rec)
    return
  endif

  if has_key(l:payload, 'result') || has_key(l:payload, 'error')
    call s:handle_response(a:key, a:rec, l:payload)
  endif
endfunction

function! s:poll_job(key) abort
  let l:rec = get(s:jobs, a:key, {})
  if empty(l:rec)
    return
  endif
  let l:ch = get(l:rec, 'channel', -1)
  if string(l:ch) ==# 'channel fail' || l:ch <= 0
    return
  endif

  while 1
    let l:line = ch_readraw(l:ch, {'timeout': 0})
    if type(l:line) != type('') || empty(l:line)
      break
    endif
    call s:process_line(a:key, l:rec, l:ch, l:line)
  endwhile

  while 1
    let l:err = ch_readraw(l:ch, {'timeout': 0, 'part': 'err'})
    if type(l:err) != type('') || empty(l:err)
      break
    endif
    if l:err =~# '^{'
      call s:process_line(a:key, l:rec, l:ch, l:err)
    endif
  endwhile

  if job_status(get(l:rec, 'job', -1)) !=# 'run'
    if get(l:rec, 'active_prompt', '') !=# ''
      call vibecoding#state#set_status('error', 'ACP process exited')
      call vibecoding#ui#refresh()
    endif
    call remove(s:jobs, a:key)
  endif
endfunction

function! s:poll_jobs(timer) abort
  if s:shutting_down
    return
  endif
  for l:key in copy(keys(s:jobs))
    call s:poll_job(l:key)
  endfor
  call s:stop_timer_if_idle()
endfunction

function! s:job_cwd(session) abort
  return get(a:session, 'cwd', getcwd())
endfunction

function! s:ensure_job(session) abort
  let l:key = s:key(get(a:session, 'id', ''))
  let l:rec = get(s:jobs, l:key, {})
  if type(l:rec) == type({}) && get(l:rec, 'job', -1) > 0 && job_status(l:rec.job) ==# 'run'
    return l:rec
  endif

  let l:cfg = vibecoding#config#get()
  if empty(l:cfg.acp_cmd)
    call s:mark_status('error', 'ACP command is not configured')
    return {}
  endif

  let l:bootstrap_kind = get(a:session, 'remote_session_ready', v:false) && !empty(get(a:session, 'remote_session_id', '')) ? 'load' : 'new'
  let l:rec = {
        \ 'key': l:key,
        \ 'job': -1,
        \ 'channel': -1,
        \ 'pending': {},
        \ 'seq': 0,
        \ 'initialized': 0,
        \ 'loaded': 0,
        \ 'session_ready': 0,
        \ 'ignore_updates': 0,
        \ 'active_prompt': '',
        \ 'last_stop_reason': '',
        \ 'session_id': get(a:session, 'id', ''),
        \ 'remote_session_id': '',
        \ 'remote_session_ready': get(a:session, 'remote_session_ready', v:false) ? 1 : 0,
        \ 'bootstrap_kind': l:bootstrap_kind,
        \ 'queued_prompt': {},
        \ 'stream_ids': {'assistant': '', 'think': ''},
        \ 'tool_msgs': {},
        \ 'cwd': s:job_cwd(a:session),
        \ }

  let l:opts = {
        \ 'in_mode': 'nl',
        \ 'out_mode': 'nl',
        \ 'err_mode': 'nl',
        \ 'cwd': l:rec.cwd,
        \ 'noblock': 1,
        \ 'env': {'VIBECODING_DIR': vibecoding#storage#base_dir() . '/acp-cli'},
        \ }
  call mkdir(l:opts.env.VIBECODING_DIR, 'p')
  let l:job = job_start(copy(l:cfg.acp_cmd), l:opts)
  if job_status(l:job) !=# 'run'
    call s:mark_status('error', 'failed to start ACP job')
    return {}
  endif

  let l:rec.job = l:job
  let l:rec.channel = job_getchannel(l:job)
  call s:store_rec(l:key, l:rec)

  let l:init_id = l:key . '-init-' . l:rec.seq
  let l:rec.seq += 1
  let l:rec.pending[l:init_id] = {'kind': 'initialize'}
  call s:store_rec(l:key, l:rec)
  call s:write(l:rec.channel, vibecoding#acp#request(l:init_id, 'initialize', vibecoding#acp#initialize_params()))
  call s:start_timer()
  return l:rec
endfunction

function! vibecoding#transport#acp#send(session, prompt) abort
  let l:session = deepcopy(a:session)
  let l:rec = s:ensure_job(l:session)
  if empty(l:rec)
    return 0
  endif

  if get(l:rec, 'active_prompt', '') !=# '' || !empty(get(l:rec, 'queued_prompt', {}))
    call s:mark_status('error', 'ACP prompt already running')
    return 0
  endif

  let l:rec.queued_prompt = {'session': l:session, 'prompt': a:prompt}
  call s:store_rec(l:rec.key, l:rec)

  call s:mark_status('sending', '')
  let l:assistant_id = vibecoding#state#append_message('assistant', '', {'pending': 1, 'transport': 'acp'})
  let l:rec.stream_ids.assistant = l:assistant_id
  call s:store_rec(l:rec.key, l:rec)

  call s:poll_jobs(0)
  call s:start_timer()
  return l:assistant_id
endfunction

function! vibecoding#transport#acp#busy() abort
  call vibecoding#state#ensure()
  let l:key = s:key(get(vibecoding#state#session(), 'id', ''))
  let l:rec = get(s:jobs, l:key, {})
  if empty(l:rec)
    return 0
  endif
  return get(l:rec, 'active_prompt', '') !=# '' || !empty(get(l:rec, 'queued_prompt', {}))
endfunction

function! vibecoding#transport#acp#shutdown() abort
  let s:shutting_down = 1
  if s:poll_timer != -1
    call timer_stop(s:poll_timer)
    let s:poll_timer = -1
  endif
  for l:key in keys(s:jobs)
    let l:rec = s:jobs[l:key]
    if type(l:rec) == type({}) && get(l:rec, 'job', -1) > 0 && job_status(l:rec.job) ==# 'run'
      call job_stop(l:rec.job)
    endif
  endfor
  let s:jobs = {}
endfunction
