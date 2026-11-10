-- GoblinomicsRelevoCodigo: o caminho a pé entre dois pontos de um mapa, pela grade do chão andável.
-- A grade vem do RelevoDados.lua (GoblinomicsRelevo), tirada do relevo do jogo por ferramentas/relevo.py: cada
-- célula tem 7,6 m e diz só se dá para andar ali. Pontes, prédios e cavernas não estão nela, então o caminho
-- daqui é um palpite bem informado, não uma promessa. Só faz conta: não anda, não clica, não mexe em nada.

local _, G = ...
G = G or {}
local R = {LIMITE = 6000}
local dados = GoblinomicsRelevo
local abertas = {}        -- [mapa] = grade já aberta (false = o mapa não tem grade)
local RAIZ2 = 2 ^ 0.5
local DX, DY, DD = {1, -1, 0, 0, 1, 1, -1, -1}, {0, 0, 1, -1, 1, -1, 1, -1}, {1, 1, 1, 1, RAIZ2, RAIZ2, RAIZ2, RAIZ2}

local function base36(c)
  if c >= 48 and c <= 57 then return c - 48 end
  return c - 87
end

-- Troca os dados (para os testes) e esquece o que já foi lido.
function R.usar(novos)
  dados, abertas = novos, {}
  R.trocas = (R.trocas or 0) + 1
end

-- Esquece as linhas já abertas de todos os mapas (as tiras ficam): depois de montar as sugestões, que pisam em
-- todos os mapas, devolve a memória. Quem precisar de uma linha de novo a abre de novo.
function R.soltar()
  for _, g in pairs(abertas) do
    if g then g.linhas, g.porTexto = {}, {} end
  end
end

-- Quanto o caminho a pé entre nós vizinhos é mais longo que a reta neste mapa, na média (1 sem grade ou sem medida).
function R.fator(mapa)
  local m = R.tem(mapa) and dados.mapas[mapa]
  return (m and tonumber(m.f)) or 1
end

-- Quantos por cento dos nós do mapa só se ligam ao resto por rampa estimada pelo terreno, sem prova (0 sem medida).
function R.estimados(mapa)
  local m = R.tem(mapa) and dados.mapas[mapa]
  return (m and tonumber(m.e)) or 0
end

function R.tem(mapa)
  return type(dados) == "table" and type(dados.mapas) == "table" and type(dados.mapas[mapa]) == "table"
end

-- Uma linha da grade, de tiras para um texto de "0" e "1". Linhas iguais dividem o mesmo texto.
local function abrir(g, n)
  local texto = g.bruto[n]
  local linha = g.porTexto[texto]
  if not linha then
    local partes, andavel, i, fim = {}, false, 1, #texto
    while i <= fim do
      local c, tamanho = texto:byte(i), nil
      if c == 122 then
        tamanho = base36(texto:byte(i + 1)) * 36 + base36(texto:byte(i + 2))
        i = i + 3
      else
        tamanho = base36(c)
        i = i + 1
      end
      if tamanho > 0 then partes[#partes + 1] = string.rep(andavel and "1" or "0", tamanho) end
      andavel = not andavel
    end
    linha = table.concat(partes)
    g.porTexto[texto] = linha
  end
  g.linhas[n] = linha
  return linha
end

-- A grade de um mapa: {w, h, lado (jardas da célula), encaixe, bruto = as linhas em tiras, linhas = as já abertas}.
-- Só separa as linhas; cada uma é aberta quando alguém pisa nela, para a lista de sugestões não pesar.
function R.grade(mapa)
  local g = abertas[mapa]
  if g ~= nil then return g or nil end
  local m = R.tem(mapa) and dados.mapas[mapa]
  if not m or type(m[1]) ~= "string" or type(m.w) ~= "number" or type(m.h) ~= "number" then
    abertas[mapa] = false
    return nil
  end
  local bruto, anterior = {}, nil
  for texto in m[1]:gmatch("%S+") do
    if texto == "=" then texto = anterior end
    bruto[#bruto + 1] = texto
    anterior = texto
  end
  if #bruto ~= m.h or not bruto[1] then
    abertas[mapa] = false
    return nil
  end
  g = {w = m.w, h = m.h, lado = tonumber(dados.lado) or 8.3333, encaixe = tonumber(dados.encaixe) or 3, bruto = bruto, linhas = {}, porTexto = {}}
  abertas[mapa] = g
  return g
end

local function anda(g, cx, cy)
  if cx < 0 or cy < 0 or cx >= g.w or cy >= g.h then return false end
  return (g.linhas[cy + 1] or abrir(g, cy + 1)):byte(cx + 1) == 49
end

-- A célula andável mais perto de um ponto (frações do mapa), até g.encaixe células; nil se não há chão por perto.
function R.celula(g, fx, fy)
  -- na borda de baixo ou da direita (fração 1) a conta daria uma célula fora da grade
  local cx, cy = math.min(g.w - 1, math.floor(fx * g.w)), math.min(g.h - 1, math.floor(fy * g.h))
  if anda(g, cx, cy) then return cx, cy end
  local melhor, mx, my
  for dy = -g.encaixe, g.encaixe do
    for dx = -g.encaixe, g.encaixe do
      if anda(g, cx + dx, cy + dy) then
        local d = dx * dx + dy * dy
        if not melhor or d < melhor then melhor, mx, my = d, cx + dx, cy + dy end
      end
    end
  end
  return mx, my
end

-- Há chão andável perto do ponto?
function R.temChao(mapa, fx, fy)
  local g = R.grade(mapa)
  if not g then return nil end
  return R.celula(g, fx, fy) ~= nil
end

-- A célula (cx, cy) da grade cai numa área cara? caro = {lado, celulas = {[linha * lado + coluna] = true}, peso}:
-- as áreas cheias de inimigos, numa grade de lado x lado sobre o mapa inteiro.
local function ehCara(g, caro, cx, cy)
  return caro.celulas[math.floor(cy * caro.lado / g.h) * caro.lado + math.floor(cx * caro.lado / g.w)] == true
end

-- Dá para ir em linha reta de uma célula a outra sem sair do chão (nem pisar em área cara)?
local function reto(g, ax, ay, bx, by, caro)
  local passos = math.max(math.abs(bx - ax), math.abs(by - ay)) * 2
  -- com áreas caras o traço reto vale por dentro ou por fora delas, mas não cruzando a borda: aí a dobra fica
  local lado = caro and ehCara(g, caro, ax, ay) or false
  local px, py = ax, ay
  for k = 1, passos do
    local t = k / passos
    local x, y = ax + (bx - ax) * t, ay + (by - ay) * t
    local cx, cy = math.floor(x + 0.5), math.floor(y + 0.5)
    -- o traço passa bem no canto entre quatro células: as quatro precisam valer
    if x % 1 == 0.5 and y % 1 == 0.5 and not (anda(g, cx, cy) and anda(g, cx - 1, cy) and anda(g, cx, cy - 1) and anda(g, cx - 1, cy - 1)) then
      return false
    end
    if cx ~= px or cy ~= py then
      if not anda(g, cx, cy) then return false end
      if caro and ehCara(g, caro, cx, cy) ~= lado then return false end
      -- passou de uma célula à vizinha pela quina: as duas do lado precisam valer (a regra da busca, abaixo), nas
      -- duas diagonais. Até a 1.65 só uma das diagonais era conferida, e na outra o traço cortava a quina da parede.
      if cx ~= px and cy ~= py and not (anda(g, cx, py) and anda(g, px, cy)) then return false end
      px, py = cx, cy
    end
  end
  return true
end

-- O caminho a pé entre dois pontos do mapa (frações de 0 a 1). Devolve o comprimento em jardas e os pontos por
-- onde ele dobra, {{fx, fy}, ...}, do começo ao fim. Sem caminho devolve nil e o motivo: "sem grade", "sem chão"
-- (um dos pontos não tem chão por perto), "longe demais" (passou do limite de células olhadas) ou "sem caminho".
-- Com `caro` (as áreas cheias de inimigos), cada passo dentro delas custa caro.peso vezes mais: o caminho dá a volta
-- quando há outro jeito e só atravessa se não houver. O quarto valor é o comprimento já com esse custo, para
-- comparar caminhos; o primeiro continua sendo a distância de verdade.
function R.caminho(mapa, fx1, fy1, fx2, fy2, limite, caro)
  local g = R.grade(mapa)
  if not g then return nil, "sem grade" end
  local ax, ay = R.celula(g, fx1, fy1)
  local bx, by = R.celula(g, fx2, fy2)
  if not ax or not bx then return nil, "sem chão" end
  if ax == bx and ay == by then return 0, {{fx1, fy1}, {fx2, fy2}} end
  limite = limite or R.LIMITE
  local w = g.w
  local inicio, fim = ay * w + ax, by * w + bx
  local custo, veio, fechado = {[inicio] = 0}, {}, {}
  local pesos, celulas, tamanho = {}, {}, 0
  local function poe(peso, celula)
    tamanho = tamanho + 1
    local i = tamanho
    while i > 1 do
      local pai = (i - i % 2) / 2
      if pesos[pai] <= peso then break end
      pesos[i], celulas[i] = pesos[pai], celulas[pai]
      i = pai
    end
    pesos[i], celulas[i] = peso, celula
  end
  local function tira()
    local celula = celulas[1]
    local peso, ultimaCelula = pesos[tamanho], celulas[tamanho]
    tamanho = tamanho - 1
    local i = 1
    while true do
      local filho = i * 2
      if filho > tamanho then break end
      if filho < tamanho and pesos[filho + 1] < pesos[filho] then filho = filho + 1 end
      if pesos[filho] >= peso then break end
      pesos[i], celulas[i] = pesos[filho], celulas[filho]
      i = filho
    end
    if tamanho > 0 then pesos[i], celulas[i] = peso, ultimaCelula end
    return celula
  end
  local function falta(cx, cy)
    local dx, dy = math.abs(cx - bx), math.abs(cy - by)
    return (dx > dy) and (dx + dy * (RAIZ2 - 1)) or (dy + dx * (RAIZ2 - 1))
  end
  poe(falta(ax, ay), inicio)
  local olhadas = 0
  while tamanho > 0 do
    local n = tira()
    if n == fim then break end
    if not fechado[n] then
      fechado[n] = true
      olhadas = olhadas + 1
      if olhadas > limite then return nil, "longe demais" end
      local cx = n % w
      local cy = (n - cx) / w
      local aqui = custo[n]
      for k = 1, 8 do
        local nx, ny = cx + DX[k], cy + DY[k]
        -- na diagonal, as duas células do lado também precisam valer: não se corta a quina de uma parede
        if anda(g, nx, ny) and (k <= 4 or (anda(g, nx, cy) and anda(g, cx, ny))) then
          local v = ny * w + nx
          local novo = aqui + ((caro and ehCara(g, caro, nx, ny)) and DD[k] * caro.peso or DD[k])
          if not fechado[v] and novo < (custo[v] or math.huge) then
            custo[v], veio[v] = novo, n
            -- o que falta pesa um milésimo a mais: entre células de mesmo total, sai antes a que está mais perto
            -- do fim. Sem isso, em chão aberto, a busca abria todas as empatadas e estourava o limite à toa.
            poe(novo + falta(nx, ny) * 1.001, v)
          end
        end
      end
    end
  end
  if not custo[fim] or (fim ~= inicio and not veio[fim]) then return nil, "sem caminho" end
  -- de trás para a frente, e depois só as dobras: de cada ponto, o mais distante que se alcança em linha reta
  local volta, n = {}, fim
  while n do
    volta[#volta + 1] = n
    n = veio[n]
  end
  local ida = {}
  for k = #volta, 1, -1 do ida[#ida + 1] = volta[k] end
  local pontos, i = {{fx1, fy1}}, 1
  while i < #ida do
    local cx = ida[i] % w
    local cy = (ida[i] - cx) / w
    local j = #ida
    while j > i + 1 do
      local ox = ida[j] % w
      if reto(g, cx, cy, ox, (ida[j] - ox) / w, caro) then break end
      j = j - 1
    end
    i = j
    if i < #ida then
      local ox = ida[i] % w
      pontos[#pontos + 1] = {(ox + 0.5) / w, ((ida[i] - ox) / w + 0.5) / g.h}
    end
  end
  pontos[#pontos + 1] = {fx2, fy2}
  -- o comprimento é o do traço já alisado (o da grade, só com passos retos e diagonais, exagera até 8%)
  local jardas = 0
  for k = 2, #pontos do
    jardas = jardas + (((pontos[k][1] - pontos[k - 1][1]) * w) ^ 2 + ((pontos[k][2] - pontos[k - 1][2]) * g.h) ^ 2) ^ 0.5
  end
  -- com custo: a mesma distância, aumentada na proporção em que os passos caros pesaram no caminho da grade
  local plano = 0
  for k = 2, #ida do
    local salto = math.abs(ida[k] - ida[k - 1])
    plano = plano + ((salto == 1 or salto == w) and 1 or RAIZ2)
  end
  local comCusto = (caro and plano > 0) and jardas * g.lado * custo[fim] / plano or jardas * g.lado
  return jardas * g.lado, pontos, olhadas, comCusto
end

G.relevo = R
