-- GoblinomicsColeta: anota, enquanto você joga, por onde o personagem andou e o que cada colheita e cada pescaria
-- rendeu. Serve para corrigir o relevo das rotas (onde dá mesmo para andar) e as tabelas de coleta e pesca.
-- Vem desligada: liga-se em Coleta > Ajustes das rotas. Fica tudo em GoblinomicsOpcoes.coletado, no arquivo de
-- dados salvos do addon; nada é enviado a lugar nenhum. O addon só lê o que o jogo mostra: não anda, não colhe,
-- não pesca e não clica em nada.
--   coletado = {v = 1, desde = hora, n = trechos guardados,
--     mapas = {[mapa] = {w, h}}           a grade do mapa (a do relevo, células de 7,6 m; 500 x 500 sem relevo)
--     chao  = {[mapa] = {[linha * w + coluna] = 1}}   trechos em que o personagem esteve a pé ou montado
--     agua  = {[mapa] = {...}}            trechos em que esteve nadando
--     ev    = {{hora, tipo, mapa, x, y, nome, item, quantos, item, quantos...}}
--             tipo: e erva, m minério, c esfolamento, p pesca; x e y em décimos de milésimo do mapa (-1 sem lugar);
--             nome: o nó (quando o jogo informa) ou, na pesca, o lugar}

local _, G = ...
G = G or {}
local C = {PASSO = 0.5, MAX_TRECHOS = 120000, MAX_EVENTOS = 3000, SALTO = 6, EMENDA = 1.5, MESMO_NO = 12, CONFIRMAR = 10,
  JANELA = {e = 5, m = 5, c = 5, p = 40}, ABRIR = {e = 10, m = 10, c = 10, p = 45}, FOLGA = 1,
  BYTES_DO_TRECHO = 14, BYTES_DO_EVENTO = 70}
local MAGIAS = {[2366] = "e", [2368] = "e", [3570] = "e", [11993] = "e", [2575] = "m", [2576] = "m", [3564] = "m", [10248] = "m",
  [8613] = "c", [8617] = "c", [8618] = "c", [10768] = "c", [7620] = "p", [7731] = "p", [7732] = "p", [18248] = "p", [131474] = "p"}
local TIPO_DA_MAGIA = {["Herb Gathering"] = "e", ["Mining"] = "m", ["Skinning"] = "c", ["Fishing"] = "p"}
local CAMPOS = {"mapas", "chao", "agua", "ev"}
local anterior, ultimo, alvo, padroes, pedido, nomesLidos
-- O saque: com a janela de saque aberta ("sim" = é do último evento, "nao" = é de outra coisa); depois de
-- fechada, vale até `ateQuando`. Cliente que não avisa da janela (viuJanela = false) cai no relógio do lançamento.
local saque, ateQuando, viuJanela = nil, nil, false

-- e, m, c ou p para uma magia de coleta; nil para as outras. Em cliente que não é em inglês o nome vem traduzido:
-- os nomes das magias conhecidas entram na lista na primeira consulta.
local function tipoDaMagia(id)
  if not id then return nil end
  if MAGIAS[id] then return MAGIAS[id] end
  local nomeDe = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
  if not nomeDe then return nil end
  if not nomesLidos then
    nomesLidos = true
    for conhecida, tipo in pairs(MAGIAS) do
      local ok, n = pcall(nomeDe, conhecida)
      if ok and type(n) == "string" and n ~= "" and not TIPO_DA_MAGIA[n] then TIPO_DA_MAGIA[n] = tipo end
    end
  end
  local ok, n = pcall(nomeDe, id)
  return ok and n and TIPO_DA_MAGIA[n] or nil
end

function C.ligada()
  return type(GoblinomicsOpcoes) == "table" and GoblinomicsOpcoes.coletar == true
end

-- O que já foi guardado, sem criar nada.
local function guardado()
  local d = type(GoblinomicsOpcoes) == "table" and GoblinomicsOpcoes.coletado
  return (type(d) == "table" and d.v == 1) and d or nil
end

local function dados()
  if type(GoblinomicsOpcoes) ~= "table" then return nil end
  local d = guardado()
  if not d then
    d = {v = 1, desde = time(), n = 0}
    GoblinomicsOpcoes.coletado = d
  end
  for _, campo in ipairs(CAMPOS) do
    if type(d[campo]) ~= "table" then d[campo] = {} end
  end
  if type(d.n) ~= "number" then d.n = 0 end
  return d
end

-- Onde o personagem está: mapa e frações do mapa (as mesmas do relevo e do GatherMate2). Os testes trocam esta função.
function C.onde()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local mapa = C_Map.GetBestMapForUnit("player")
  local p = mapa and C_Map.GetPlayerMapPosition(mapa, "player")
  if not p then return nil end
  local x, y
  if type(p.GetXY) == "function" then x, y = p:GetXY() else x, y = p.x, p.y end
  if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) or x < 0 or y < 0 or x > 1 or y > 1 then return nil end
  return mapa, x, y
end

-- No ar, morto, caindo ou em masmorra, a posição não diz nada sobre o chão. Parado também não: em zepelim, barco
-- e elevador o personagem muda de lugar sem andar, e o trajeto não é chão.
function C.foraDoChao()
  if UnitOnTaxi and UnitOnTaxi("player") then return true end
  if IsFlying and IsFlying() then return true end
  if IsFalling and IsFalling() then return true end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
  if IsInInstance and IsInInstance() then return true end
  if GetUnitSpeed and (GetUnitSpeed("player") or 0) <= 0 then return true end
  return false
end

local function gradeDo(d, mapa)
  local g = d.mapas[mapa]
  if type(g) == "table" and type(g[1]) == "number" and type(g[2]) == "number" then return g[1], g[2] end
  local m = GoblinomicsRelevo and type(GoblinomicsRelevo.mapas) == "table" and GoblinomicsRelevo.mapas[mapa]
  local w, h = 500, 500
  if type(m) == "table" and type(m.w) == "number" and type(m.h) == "number" then w, h = m.w, m.h end
  d.mapas[mapa] = {w, h}
  return w, h
end

local function marcar(d, conjunto, indice)
  if conjunto[indice] then return end
  if d.n >= C.MAX_TRECHOS then d.cheio = true; return end
  conjunto[indice] = 1
  d.n = d.n + 1
end

-- Uma olhada na posição. Entre duas olhadas seguidas e próximas, os trechos do meio também contam (a montaria
-- anda mais de um trecho a cada meio segundo).
function C.amostrar(agora)
  if not C.ligada() then anterior = nil; return end
  local d = dados()
  if not d or C.foraDoChao() then anterior = nil; return end
  local mapa, x, y = C.onde()
  if not mapa then anterior = nil; return end
  local w, h = gradeDo(d, mapa)
  local cx, cy = math.min(w - 1, math.floor(x * w)), math.min(h - 1, math.floor(y * h))
  local nadando = (IsSwimming and IsSwimming()) and true or false
  agora = agora or (GetTime and GetTime()) or time()
  local a = anterior
  local emenda = a and a.mapa == mapa and a.nadando == nadando and agora - a.t <= C.EMENDA
  if emenda and a.cx == cx and a.cy == cy then a.t = agora; return end
  local grupo = nadando and d.agua or d.chao
  if type(grupo[mapa]) ~= "table" then grupo[mapa] = {} end
  local conjunto = grupo[mapa]
  if emenda then
    local dx, dy = cx - a.cx, cy - a.cy
    local passos = math.max(math.abs(dx), math.abs(dy))
    if passos <= C.SALTO then
      for k = 1, passos - 1 do
        marcar(d, conjunto, math.floor(a.cy + dy * k / passos + 0.5) * w + math.floor(a.cx + dx * k / passos + 0.5))
      end
    end
  end
  marcar(d, conjunto, cy * w + cx)
  if not a then a = {}; anterior = a end
  a.mapa, a.cx, a.cy, a.nadando, a.t = mapa, cx, cy, nadando, agora
end

-- ---- Colheitas e pescarias ----

local function aoLancar(tipo)
  local d = dados()
  if not d then return end
  local t = time()
  local mapa, x, y = C.onde()
  local px, py = x and math.floor(x * 10000 + 0.5) or -1, y and math.floor(y * 10000 + 0.5) or -1
  local u = ultimo
  if u and u[2] == tipo then
    -- a pesca avisa duas vezes do mesmo lançamento; o veio leva vários golpes e a erva às vezes falha e repete
    if tipo == "p" and t - u[1] <= 2 then return end
    -- o esfolamento é um lançamento por criatura, e nó que já deu saque está colhido: esses não se fundem
    if (tipo == "e" or tipo == "m") and #u <= 6 and t - u[1] <= C.MESMO_NO and u[3] == (mapa or 0) and math.abs(u[4] - px) <= 20 and math.abs(u[5] - py) <= 20 then
      u[1] = t
      return
    end
  end
  local nome = ""
  if tipo == "p" then
    nome = (GetSubZoneText and GetSubZoneText()) or ""
    if nome == "" then nome = (GetZoneText and GetZoneText()) or "" end
  elseif alvo and t - alvo.t <= 15 then
    nome = alvo.nome
  end
  ultimo = {t, tipo, mapa or 0, px, py, nome}
  saque, ateQuando = nil, nil
  d.ev[#d.ev + 1] = ultimo
  while #d.ev > C.MAX_EVENTOS do table.remove(d.ev, 1) end
end

-- Os avisos de saque do próprio personagem, a partir dos textos do jogo (com reserva em inglês).
local function osPadroes()
  if padroes then return padroes end
  padroes = {}
  local function juntar(formato, comQuantidade)
    if type(formato) ~= "string" then return end
    formato = formato:gsub("%%%d%$", "%%")      -- em algumas línguas o texto vem como %1$s, %2$d
    local p = formato:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    p = p:gsub("%%s", "(.+)")
    p = p:gsub("%%d", "(%%d+)")
    padroes[#padroes + 1] = {"^" .. p .. "$", comQuantidade}
  end
  juntar(_G.LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.", true)
  juntar(_G.LOOT_ITEM_PUSHED_SELF_MULTIPLE or "You receive item: %sx%d.", true)
  juntar(_G.LOOT_ITEM_SELF or "You receive loot: %s.", false)
  juntar(_G.LOOT_ITEM_PUSHED_SELF or "You receive item: %s.", false)
  return padroes
end

local function aoSaquear(texto)
  local u = ultimo
  if not u or type(texto) ~= "string" then return end
  if viuJanela then
    if saque ~= "sim" and not (ateQuando and time() <= ateQuando) then return end
  elseif time() - u[1] > (C.JANELA[u[2]] or 5) then
    return
  end
  for _, par in ipairs(osPadroes()) do
    local link, quantos = string.match(texto, par[1])
    if link then
      local id = tonumber(string.match(link, "item:(%d+)"))
      quantos = par[2] and tonumber(quantos) or 1
      if not id or not quantos then return end
      for k = 7, #u, 2 do
        if u[k] == id then u[k + 1] = u[k + 1] + quantos; return end
      end
      u[#u + 1] = id
      u[#u + 1] = quantos
      return
    end
  end
end

function C.aoEvento(evento, a, b, c, d)
  if evento == "CHAT_MSG_LOOT" then
    if C.ligada() then aoSaquear(a) end
    return
  end
  if evento == "LOOT_READY" then
    -- a janela de saque abriu: é do último evento se veio logo depois dele e, na pesca, se o jogo diz que é peixe
    viuJanela = true
    local u = ultimo
    if C.ligada() and u and time() - u[1] <= (C.ABRIR[u[2]] or 10) and not (u[2] == "p" and IsFishingLoot and not IsFishingLoot()) then
      saque = "sim"
    else
      saque = "nao"
    end
    return
  end
  if evento == "LOOT_CLOSED" then
    -- os avisos de saque podem chegar um instante depois de a janela fechar
    ateQuando = (saque == "sim") and (time() + C.FOLGA) or nil
    saque = "nao"
    return
  end
  if a ~= "player" or not C.ligada() then return end
  if evento == "UNIT_SPELLCAST_SENT" then
    -- unidade, alvo, lançamento, magia: só o alvo de uma magia de coleta é nome de nó
    alvo = nil
    if tipoDaMagia(d) and type(b) == "string" and b ~= "" then alvo = {nome = b, t = time()} end
    return
  end
  -- UNIT_SPELLCAST_SUCCEEDED e UNIT_SPELLCAST_CHANNEL_START: unidade, lançamento, magia
  local tipo = tipoDaMagia(c)
  if tipo and (evento == "UNIT_SPELLCAST_SUCCEEDED" or tipo == "p") then aoLancar(tipo) end
end

-- ---- Estado, liga e desliga, esvaziar ----

-- trechos de chão e de água guardados, eventos, tamanho aproximado no arquivo (KB) e se o teto foi atingido.
function C.estado()
  local d = guardado()
  if not d then return 0, 0, 0, false end
  local eventos = type(d.ev) == "table" and #d.ev or 0
  local trechos = type(d.n) == "number" and d.n or 0
  return trechos, eventos, math.floor((trechos * C.BYTES_DO_TRECHO + eventos * C.BYTES_DO_EVENTO) / 1024 + 0.5), d.cheio == true
end

function C.alternar()
  if type(GoblinomicsOpcoes) ~= "table" then return end
  GoblinomicsOpcoes.coletar = (not C.ligada()) and true or nil
  anterior, ultimo, alvo, saque, ateQuando = nil, nil, nil, nil, nil
end

-- Apagar pede dois cliques em até 10 segundos. Devolve true quando apagou.
function C.esvaziar()
  local t = time()
  if pedido and t - pedido <= C.CONFIRMAR then
    pedido = nil
    if type(GoblinomicsOpcoes) == "table" then GoblinomicsOpcoes.coletado = nil end
    anterior, ultimo = nil, nil
    return true
  end
  pedido = t
  return false
end

function C.pedindoConfirmacao()
  return pedido ~= nil and time() - pedido <= C.CONFIRMAR
end

G.passiva = C
if CreateFrame then
  local quadro = CreateFrame("Frame")
  for _, evento in ipairs({"CHAT_MSG_LOOT", "LOOT_READY", "LOOT_CLOSED"}) do
    pcall(quadro.RegisterEvent, quadro, evento)
  end
  -- os de lançamento, só os do próprio personagem (sem isso o jogo entrega os de todo mundo em volta)
  for _, evento in ipairs({"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_CHANNEL_START"}) do
    if not (quadro.RegisterUnitEvent and pcall(quadro.RegisterUnitEvent, quadro, evento, "player")) then
      pcall(quadro.RegisterEvent, quadro, evento)
    end
  end
  quadro:SetScript("OnEvent", function(_, evento, a, b, c, d) pcall(C.aoEvento, evento, a, b, c, d) end)
  local soma = 0
  quadro:SetScript("OnUpdate", function(_, dt)
    soma = soma + (dt or 0)
    if soma < C.PASSO then return end
    soma = 0
    if GoblinomicsOpcoes and GoblinomicsOpcoes.coletar == true then pcall(C.amostrar) end
  end)
end
