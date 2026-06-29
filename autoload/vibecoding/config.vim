function! vibecoding#config#defaults() abort
  return {
        \ 'transport': 'acp',
        \ 'acp_cmd': [],
        \ 'data_dir': '',
        \ 'sidebar_width': 34,
        \ 'input_height': 7,
        \ 'mock_stream': 1,
        \ 'mock_chunk_size': 24,
        \ 'mock_delay_ms': 120,
        \ 'auto_insert': 1,
        \ }
endfunction

function! vibecoding#config#get() abort
  let l:cfg = deepcopy(vibecoding#config#defaults())

  if exists('g:vibecoding_transport')
    let l:cfg.transport = g:vibecoding_transport
  endif
  if exists('g:vibecoding_acp_cmd')
    if type(g:vibecoding_acp_cmd) == type([])
      let l:cfg.acp_cmd = copy(g:vibecoding_acp_cmd)
    elseif type(g:vibecoding_acp_cmd) == type('')
      let l:cfg.acp_cmd = [g:vibecoding_acp_cmd]
    endif
  endif
  if exists('g:vibecoding_data_dir') && !empty(g:vibecoding_data_dir)
    let l:cfg.data_dir = g:vibecoding_data_dir
  endif
  if exists('g:vibecoding_sidebar_width')
    let l:cfg.sidebar_width = g:vibecoding_sidebar_width
  endif
  if exists('g:vibecoding_input_height')
    let l:cfg.input_height = g:vibecoding_input_height
  endif
  if exists('g:vibecoding_mock_stream')
    let l:cfg.mock_stream = g:vibecoding_mock_stream ? 1 : 0
  endif
  if exists('g:vibecoding_mock_chunk_size')
    let l:cfg.mock_chunk_size = g:vibecoding_mock_chunk_size
  endif
  if exists('g:vibecoding_mock_delay_ms')
    let l:cfg.mock_delay_ms = g:vibecoding_mock_delay_ms
  endif
  if exists('g:vibecoding_auto_insert')
    let l:cfg.auto_insert = g:vibecoding_auto_insert ? 1 : 0
  endif
  if empty(l:cfg.acp_cmd) && l:cfg.transport ==# 'acp'
    if executable('/home/free/go/bin/vibecoding')
      let l:cfg.acp_cmd = ['/home/free/go/bin/vibecoding', 'acp', '-M', 'yolo']
    else
      let l:cfg.acp_cmd = ['vibecoding', 'acp', '-M', 'yolo']
    endif
  endif

  return l:cfg
endfunction
