/* Telas do painel que acompanham o aplicativo: conferência, providências, histórico, comparativo,
   assinaturas, transferência, secretarias, envios do app, auditoria e usuários. */
const PERFIS_NOME = {admin: 'Administrador', vistoriador: 'Vistoriador', gestor_secretaria: 'Gestor da Secretaria', consulta: 'Consulta'};
const nomePerfil = p => PERFIS_NOME[p] || p;
const MOTIVOS_REVISAO = {
  banco_zerado: 'O banco do computador foi zerado depois que o aplicativo baixou os dados.',
  ja_existe: 'Este veículo já tem uma vistoria igual ou mais nova no computador.',
  excluido: 'O veículo foi excluído do cadastro.',
  vistoria_mais_recente: 'O computador tem uma vistoria mais recente que a base usada no celular.',
  identificacao_duplicada: 'A placa ou o patrimônio informados já pertencem a outro cadastro.',
};
const falha = e => { if (e.sessao) location.reload(); else alert(e.message); };
const nomeTipoVistoria = id => ((cfg && cfg.tipos_vistoria || []).find(t => t.id === (id || 'periodica')) || {titulo: id}).titulo;
const hoje = () => new Date().toISOString().slice(0, 10);

function gen(html) {
  $('#gen').innerHTML = html;
  $('#mGen').classList.add('aberto');
  $$('#gen [data-fechar-gen]').forEach(b => b.onclick = () => $('#mGen').classList.remove('aberto'));
}
const fecharGen = () => $('#mGen').classList.remove('aberto');
const cabGen = (icone, titulo) => `<h2><i class="fa-solid ${icone}"></i> ${titulo}
  <button class="btn sec peq fechar" data-fechar-gen><i class="fa-solid fa-xmark"></i> Fechar</button></h2>`;
const opcoes = (lista, sel) => lista.map(x => `<option value="${esc(x.v ?? x)}" ${(x.v ?? x) === sel ? 'selected' : ''}>${esc(x.t ?? x)}</option>`).join('');

/* ---------------------------------------------------------------- detalhe do veículo ---- */
function respostaDoRoteiro(r, i) {
  const resp = (cfg.implemento.respostas.find(x => x.id === (r.itens || {})[i.id]) || {}).titulo || 'Não respondido';
  const c = (r.contagens || {})[i.id];
  return `${resp}${c ? ` (${c.faltando ? c.faltando + ' de ' : ''}${c.total})` : ''}`;
}
function blocoVistoria(v) {
  const kv = [];
  const par = (rot, val) => { if (val) kv.push(`<div><span>${rot}:</span> <b>${esc(val)}</b></div>`); };
  par('Tipo de vistoria', nomeTipoVistoria(v.tipo_vistoria));
  par('Detalhe', v.tipo_detalhe);
  par('Motorista', v.motorista ? `${v.motorista}${v.motorista_matricula ? ' (mat. ' + v.motorista_matricula + ')' : ''}` : '');
  par('Posse', v.posse && v.posse !== 'Próprio' ? v.posse : '');
  par('Cedente', v.cedente); par('Cedido a', v.cessionario);
  par('Nova placa patrimonial', v.placa_patrimonial_nova);
  const r = v.roteiro_obj;
  if (r) {
    par('Implemento', r.tipo); par('Acoplamento', r.acoplamento); par('Acionamento', r.acionamento); par('Conservação', r.conservacao);
    const lista = [...cfg.implemento.itens, ...((cfg.implemento.por_tipo || {})[r.tipo] || [])];
    lista.forEach(i => par(i.titulo, respostaDoRoteiro(r, i)));
  }
  const faixas = [];
  if (v.alerta_hodometro) faixas.push(`<div class="faixa med"><i class="fa-solid fa-gauge-high"></i> <b>${v.categoria === 'Máquina' ? 'Horímetro' : 'Hodômetro'} suspeito:</b> ${esc(v.alerta_hodometro)}</div>`);
  if (v.pendencia_grave === 'Sim') faixas.push(`<div class="faixa ruim"><i class="fa-solid fa-triangle-exclamation"></i> <b>Pendência grave:</b> ${esc(v.pendencia_grave_motivo || 'sem descrição')}</div>`);
  return `<div class="bloco"><h3><i class="fa-solid fa-clipboard-list"></i> Dados do aplicativo</h3>${faixas.join('')}
    <div class="kv">${kv.join('') || '<i>Sem dados adicionais.</i>'}</div></div>`;
}
function blocoConferencia(v, pode) {
  const c = v.conferencia;
  let faixa = '<i>Esta vistoria ainda não foi concluída.</i>';
  if (c === 'aguardando') faixa = '<div class="faixa med"><i class="fa-solid fa-hourglass-half"></i> Aguardando conferência.</div>';
  if (c === 'aprovada') faixa = `<div class="faixa boa"><i class="fa-solid fa-circle-check"></i> Aprovada por <b>${esc(v.conferencia_por)}</b> em ${fmtData(v.conferencia_em)}.</div>`;
  if (c === 'devolvida') faixa = `<div class="faixa ruim"><i class="fa-solid fa-rotate-left"></i> Devolvida por <b>${esc(v.conferencia_por)}</b> em ${fmtData(v.conferencia_em)}: ${esc(v.conferencia_motivo)}</div>`;
  const botoes = pode && v.status === 'concluido' ? `<div class="acoes" style="margin-top:8px;padding-top:8px">
      <button class="btn verde so-conferir" id="cAprovar"><i class="fa-solid fa-check"></i> Aprovar</button>
      <button class="btn verm so-conferir" id="cDevolver"><i class="fa-solid fa-rotate-left"></i> Devolver para complemento</button></div>` : '';
  return `<div class="bloco"><h3><i class="fa-solid fa-user-check"></i> Conferência</h3>${v.status === 'concluido' ? faixa : '<i>Só vistorias concluídas são conferidas.</i>'}${botoes}</div>`;
}
function blocoProvidencias(lista, pode) {
  if (!lista.length) return '';
  const linhas = lista.map(p => `<tr><td>${p.tipo === 'placa' ? '<i class="fa-solid fa-tag"></i> Placa' : '<i class="fa-solid fa-triangle-exclamation"></i> Pendência'}</td>
    <td>${esc(p.descricao)}<br><small>aberta em ${fmtData(p.criada_em)}</small></td>
    <td>${p.estado === 'aberta'
      ? `<span class="badge b-pendente">Aberta</span> ${pode ? `<button class="btn sec peq" data-baixar="${p.id}" data-tipo="${esc(p.tipo)}">Dar baixa</button>` : ''}`
      : `<span class="badge b-concluido">Baixada</span><br><small>${esc(p.baixada_por)} · ${fmtData(p.baixada_em)}<br>${esc(p.baixa_texto)}</small>`}</td></tr>`).join('');
  return `<div class="bloco"><h3><i class="fa-solid fa-list-check"></i> Providências</h3>
    <table class="lista-h"><tbody>${linhas}</tbody></table></div>`;
}
function blocoAssinaturas(a) {
  if (!a) return '';
  const r = a.responsavel;
  return `<div class="bloco"><h3><i class="fa-solid fa-signature"></i> Assinaturas</h3>
    <div class="assin"><figure><img src="${a.vistoriador}" alt="Assinatura do vistoriador"><span>Vistoriador</span></figure>
    ${r ? `<figure><img src="${r.url}" alt="Assinatura do responsável"><span>${esc(r.nome)}${r.matricula ? ' · mat. ' + esc(r.matricula) : ''}<br>Responsável</span></figure>`
        : `<div class="faixa med" style="align-self:center"><b>Sem responsável no local:</b> ${esc(a.sem_responsavel)}</div>`}</div>
    <div class="faixa ${a.intacta ? 'boa' : 'ruim'}"><i class="fa-solid fa-${a.intacta ? 'shield-halved' : 'triangle-exclamation'}"></i>
      ${a.intacta ? 'Vistoria intacta: nada foi alterado depois da assinatura.' : 'Atenção: a vistoria foi alterada depois da assinatura.'} Assinada em ${fmtData(a.em)}.</div>
    <div class="codigo">Código de integridade: ${esc(a.integridade)}</div></div>`;
}
function blocoHistorico(hist) {
  if (!hist.length) return '<div class="bloco"><h3><i class="fa-solid fa-clock-rotate-left"></i> Vistorias anteriores</h3><i>Nenhuma vistoria anterior guardada.</i></div>';
  const comparar = id => `<select data-comp-com="${id}" style="width:auto;padding:4px"><option value="">com a vistoria atual</option>${hist.filter(h => h.id !== id).map(h => `<option value="${h.id}">com a de ${fmtData(h.fim || h.em)}</option>`).join('')}</select>`;
  const linhas = hist.map(h => `<tr><td>${fmtData(h.fim || h.em)}</td><td>${esc(nomeTipoVistoria(h.tipo))}</td><td>${esc(h.situacao)}</td>
    <td>${esc(h.odometro)}</td><td>${esc(h.vistoriador)}</td><td>${h.n_fotos} fotos</td><td style="white-space:nowrap">
    <button class="btn sec peq" data-h-ver="${h.id}">Ver</button> <button class="btn sec peq" data-h-pdf="${h.id}"><i class="fa-solid fa-file-pdf"></i></button>
    <button class="btn peq" data-h-comp="${h.id}">Comparar</button> ${comparar(h.id)}</td></tr>`).join('');
  return `<div class="bloco"><h3><i class="fa-solid fa-clock-rotate-left"></i> Vistorias anteriores</h3><div class="tab-wrap" style="max-height:260px">
    <table class="lista-h"><thead><tr><th>Data</th><th>Tipo</th><th>Situação</th><th>Hodômetro</th><th>Vistoriador</th><th></th><th></th></tr></thead><tbody>${linhas}</tbody></table></div></div>`;
}
function blocoLotacao(j) {
  const ts = j.transferencias || [];
  const linhas = ts.map(t => `<tr><td>${esc(t.data)}</td><td>${esc(t.origem) || '—'} → <b>${esc(t.destino)}</b></td>
    <td>${t.correcao ? '<span class="badge b-pendente">Correção</span>' : 'Transferência'}${t.motivo ? '<br><small>' + esc(t.motivo) + '</small>' : ''}</td>
    <td>${esc(t.registrado_por)}</td><td>${t.url ? `<a href="${t.url}" target="_blank"><i class="fa-solid fa-file-pdf"></i> Termo</a>` : ''}</td></tr>`).join('');
  const botoes = j.pode_transferir ? `<div class="acoes" style="margin-top:8px;padding-top:8px">
      <button class="btn sec" id="tTransferir"><i class="fa-solid fa-right-left"></i> Transferir de secretaria</button>
      <button class="btn sec" id="tCorrigir"><i class="fa-solid fa-pen"></i> Corrigir secretaria do cadastro</button></div>` : '';
  return `<div class="bloco"><h3><i class="fa-solid fa-building"></i> Lotação</h3>
    ${ts.length ? `<table class="lista-h"><tbody>${linhas}</tbody></table>` : '<i>Sem transferências registradas.</i>'}${botoes}</div>`;
}

async function completarDetalhe(v) {
  let j, hist = [];
  try {
    j = await api('/api/veiculos/' + v.id);
    hist = (await api(`/api/veiculos/${v.id}/historico`)).vistorias;
  } catch (e) { if (!j) return; }
  const box = $('#detExtra');
  if (!box) return;
  box.innerHTML = blocoVistoria(j.veiculo) + blocoConferencia(j.veiculo, j.pode_conferir) + blocoProvidencias(j.providencias, j.pode_conferir)
    + blocoAssinaturas(j.assinatura) + blocoHistorico(hist) + blocoLotacao(j);
  const recarregar = async () => { try { renderDetalhe((await api('/api/veiculos/' + v.id)).veiculo); } catch (e) { falha(e); } };
  const ap = $('#cAprovar');
  if (ap) ap.onclick = async () => {
    try { renderDetalhe((await post(`/api/veiculos/${v.id}/conferencia`, {decisao: 'aprovar'})).veiculo); } catch (e) { falha(e); }
  };
  const dv = $('#cDevolver');
  if (dv) dv.onclick = () => {
    gen(`${cabGen('rotate-left', 'Devolver ' + esc(v.chave))}
      <label>O que precisa ser refeito?</label><textarea id="dvMotivo" rows="3"></textarea>
      <label>Etapas de foto a refazer (deixe vazio para devolver só os dados)</label>
      <div class="marcas">${j.veiculo.etapas.map(e => `<label><input type="checkbox" data-etapa="${e.id}"> ${esc(e.titulo)}</label>`).join('')}</div>
      <div class="erro" id="dvErro"></div>
      <div class="acoes"><button class="btn verm" id="dvOk"><i class="fa-solid fa-rotate-left"></i> Devolver</button></div>`);
    $('#dvOk').onclick = async () => {
      try {
        const etapas = $$('#gen [data-etapa]').filter(c => c.checked).map(c => c.dataset.etapa);
        const r = await post(`/api/veiculos/${v.id}/conferencia`, {decisao: 'devolver', motivo: $('#dvMotivo').value, etapas});
        fecharGen(); renderDetalhe(r.veiculo);
      } catch (e) { e.sessao ? falha(e) : $('#dvErro').textContent = e.message; }
    };
  };
  $$('#detExtra [data-baixar]').forEach(b => b.onclick = async () => {
    const texto = prompt('Descreva o que foi feito:'); if (!texto) return;
    const dados = {texto};
    if (b.dataset.tipo === 'placa' && admin() && confirm('Atualizar agora o número do patrimônio no cadastro com a placa nova?')) dados.atualizar = true;
    try { await post(`/api/providencias/${b.dataset.baixar}/baixar`, dados); recarregar(); } catch (e) { falha(e); }
  });
  $$('#detExtra [data-h-pdf]').forEach(b => b.onclick = async () => {
    b.disabled = true;
    try { window.open((await post(`/api/historico/${b.dataset.hPdf}/pdf`)).url, '_blank'); } catch (e) { falha(e); }
    b.disabled = false;
  });
  $$('#detExtra [data-h-comp]').forEach(b => b.onclick = async () => {
    const id = b.dataset.hComp, outra = $(`#detExtra [data-comp-com="${id}"]`).value;
    b.disabled = true;
    try { window.open((await post(`/api/historico/${id}/comparativo`, outra ? {atual: Number(outra)} : {})).url, '_blank'); } catch (e) { falha(e); }
    b.disabled = false;
  });
  $$('#detExtra [data-h-ver]').forEach(b => b.onclick = async () => {
    try {
      const h = (await api('/api/historico/' + b.dataset.hVer)), x = h.vistoria;
      gen(`${cabGen('clock-rotate-left', esc(x.chave) + ' em ' + fmtData(h.fim || h.em))}
        <div class="kv">${[['Tipo', nomeTipoVistoria(x.tipo_vistoria)], ['Situação', x.situacao], ['Hodômetro', x.odometro], ['Motorista', x.motorista],
          ['Vistoriador', x.vistoriador_nome], ['Motivo de guardar', h.motivo]].map(([a, c]) => c ? `<div><span>${a}:</span> <b>${esc(c)}</b></div>` : '').join('')}</div>
        <div class="fotos">${x.fotos.map(f => `<figure><a href="${f.url}" target="_blank"><img loading="lazy" src="${f.url}" alt=""></a>
          <figcaption><b>${esc(f.etapa)}</b> ${esc(f.legenda)}</figcaption></figure>`).join('')}</div>`);
    } catch (e) { falha(e); }
  });
  const tr = $('#tTransferir'), co = $('#tCorrigir');
  const secretarias = async () => (await api('/api/secretarias')).secretarias.filter(s => s.nome !== j.veiculo.secretaria);
  if (tr) tr.onclick = async () => {
    const lista = await secretarias();
    gen(`${cabGen('right-left', 'Transferir ' + esc(v.chave))}
      <p>Hoje o veículo está em <b>${esc(j.veiculo.secretaria) || 'nenhuma secretaria'}</b>. A transferência exige o termo assinado e digitalizado (PDF, JPG ou PNG).</p>
      <label>Secretaria de destino</label><select id="trDestino">${lista.map(s => `<option value="${s.id}">${esc(s.nome)}</option>`).join('')}</select>
      <label>Data do lançamento</label><input type="text" id="trData" value="${hoje()}" placeholder="AAAA-MM-DD">
      <label>Motivo (opcional)</label><input type="text" id="trMotivo">
      <label>Termo de transferência</label><input type="file" id="trArq" accept=".pdf,.jpg,.jpeg,.png">
      <div class="erro" id="trErro"></div>
      <div class="acoes"><button class="btn verde" id="trOk"><i class="fa-solid fa-check"></i> Transferir</button></div>`);
    $('#trOk').onclick = async () => {
      const f = $('#trArq').files[0]; if (!f) { $('#trErro').textContent = 'Anexe o termo.'; return; }
      const qs = new URLSearchParams({tipo: 'veiculo', id: v.id, destino: $('#trDestino').value, data: $('#trData').value, motivo: $('#trMotivo').value, nome: f.name});
      try { await api('/api/transferencias?' + qs, {method: 'POST', body: f}); fecharGen(); recarregar(); }
      catch (e) { e.sessao ? falha(e) : $('#trErro').textContent = e.message; }
    };
  };
  if (co) co.onclick = async () => {
    const lista = await secretarias();
    gen(`${cabGen('pen', 'Corrigir a secretaria de ' + esc(v.chave))}
      <p>Use só quando o cadastro veio errado (planilha ou digitação). Não pede termo e fica registrado.</p>
      <label>Secretaria correta</label><select id="coDestino">${lista.map(s => `<option value="${s.id}">${esc(s.nome)}</option>`).join('')}</select>
      <label>Motivo da correção</label><input type="text" id="coMotivo">
      <div class="erro" id="coErro"></div>
      <div class="acoes"><button class="btn verde" id="coOk"><i class="fa-solid fa-check"></i> Corrigir</button></div>`);
    $('#coOk').onclick = async () => {
      try { await post('/api/correcoes', {tipo: 'veiculo', id: v.id, destino: Number($('#coDestino').value), motivo: $('#coMotivo').value}); fecharGen(); recarregar(); }
      catch (e) { e.sessao ? falha(e) : $('#coErro').textContent = e.message; }
    };
  };
}

/* ---------------------------------------------------------------- envios do aplicativo ---- */
const ESTADOS_ENVIO = {recebendo: 'Recebendo', aplicada: 'Aplicada', revisao: 'Aguardando decisão', arquivada: 'Mantida a atual'};
function miniaturas(fotos, cab) {
  return `<div class="fotos">${fotos.map(f => `<figure><a href="${f.url}" target="_blank"><img loading="lazy" src="${f.url}" alt=""></a>
    <figcaption>${esc(cab ? cab(f) : f.etapa)}</figcaption></figure>`).join('') || '<div class="vazio">Sem fotos.</div>'}</div>`;
}
async function abrirEnvios() {
  try {
    const [rev, env] = await Promise.all([api('/api/app/revisoes'), api('/api/app/envios')]);
    const cartoes = rev.revisoes.map(r => {
      const rc = r.recebida, a = r.atual;
      return `<div class="bloco" data-rev="${r.uuid}"><h3><i class="fa-solid fa-code-compare"></i> ${esc(rc.chave)} · enviada por ${esc(r.enviado_nome)} em ${fmtData(r.criado_em)}</h3>
        <div class="faixa med">${esc(MOTIVOS_REVISAO[r.motivo] || r.motivo)}</div>
        <div class="rev-par"><div><b>Recebida do celular</b><div class="kv">${[['Tipo', nomeTipoVistoria((rc.dados || {}).tipo_vistoria)], ['Situação', (rc.dados || {}).situacao],
          ['Hodômetro', (rc.dados || {}).odometro], ['Fim', fmtData(rc.fim)], ['Vistoriador', (rc.vistoriador || {}).nome]].map(([k, x]) => x ? `<div><span>${k}:</span> <b>${esc(x)}</b></div>` : '').join('')}</div>
          ${miniaturas(rc.fotos)}</div>
        <div><b>Atual no computador</b>${a ? `<div class="kv">${[['Tipo', nomeTipoVistoria(a.tipo_vistoria)], ['Situação', a.situacao], ['Hodômetro', a.odometro], ['Fim', fmtData(a.fim)],
          ['Vistoriador', a.vistoriador_nome]].map(([k, x]) => x ? `<div><span>${k}:</span> <b>${esc(x)}</b></div>` : '').join('')}</div>${miniaturas(a.fotos)}`
          : '<div class="vazio">O veículo não existe mais.</div>'}</div></div>
        <div class="acoes"><button class="btn verde" data-dec="usar"><i class="fa-solid fa-check"></i> Usar a recebida</button>
          <button class="btn sec" data-dec="manter"><i class="fa-solid fa-ban"></i> Manter a atual</button></div></div>`;
    }).join('');
    const linhas = env.envios.map(e => `<tr><td>${fmtData(e.criado_em)}</td><td>${esc(e.chave)}</td><td>${esc(e.vistoriador || e.enviado_nome)}</td>
      <td>${esc(ESTADOS_ENVIO[e.estado] || e.estado)}</td><td>${esc(MOTIVOS_REVISAO[e.motivo] ? '' : e.motivo)}</td></tr>`).join('');
    gen(`${cabGen('mobile-screen', 'Envios do aplicativo')}
      <div class="bloco"><h3><i class="fa-solid fa-file-import"></i> Arquivo do celular</h3>
        <p>Quando o Wi-Fi falha, o aplicativo grava as vistorias num arquivo <b>.pharos</b>. Copie-o para este computador e importe aqui.</p>
        <div class="acoes"><input type="file" id="arqCelular" accept=".pharos,.sigfrota">
          <button class="btn" id="bImportarCelular"><i class="fa-solid fa-upload"></i> Importar</button></div>
        <div id="resImportacao"></div></div>
      ${cartoes || '<div class="faixa boa"><i class="fa-solid fa-circle-check"></i> Nenhuma vistoria aguardando decisão.</div>'}
      <h3 style="color:var(--azul)">Últimos envios</h3><div class="tab-wrap" style="max-height:280px"><table class="lista-h">
      <thead><tr><th>Data</th><th>Veículo</th><th>Quem enviou</th><th>Situação</th><th></th></tr></thead><tbody>${linhas}</tbody></table></div>`);
    $('#bImportarCelular').onclick = async () => {
      const arq = $('#arqCelular').files[0];
      if (!arq) return alert('Escolha o arquivo .pharos copiado do celular.');
      const b = $('#bImportarCelular'), res = $('#resImportacao');
      b.disabled = true;
      res.innerHTML = '<div class="faixa med"><i class="fa-solid fa-spinner fa-spin"></i> Importando... arquivos grandes levam alguns minutos.</div>';
      try {
        const r = await api('/api/app/importar', {method: 'POST', headers: {'Content-Type': 'application/octet-stream'}, body: arq});
        const partes = [`${r.aplicadas} aplicada(s)`, `${r.revisao} aguardando decisão`, `${r.ja_recebidas} já recebida(s) antes`];
        res.innerHTML = `<div class="faixa ${r.erros.length ? 'med' : 'boa'}"><i class="fa-solid fa-circle-check"></i> ${esc(partes.join(' · '))}</div>`
          + r.erros.map(e => `<div class="faixa ruim">${esc(e)}</div>`).join('');
        setTimeout(abrirEnvios, r.erros.length ? 8000 : 2500);
      } catch (e) { res.innerHTML = ''; falha(e); } finally { b.disabled = false; }
    };
    $$('#gen [data-dec]').forEach(b => b.onclick = async () => {
      const uuid = b.closest('[data-rev]').dataset.rev;
      if (b.dataset.dec === 'usar' && !confirm('Substituir a vistoria atual pela recebida do celular?')) return;
      b.disabled = true;
      try { await post('/api/app/revisoes/' + uuid, {decisao: b.dataset.dec}); abrirEnvios(); } catch (e) { b.disabled = false; falha(e); }
    });
  } catch (e) { falha(e); }
}

/* ---------------------------------------------------------------- secretarias ---- */
async function abrirSecretarias() {
  try {
    const j = await api('/api/secretarias');
    const linhas = j.secretarias.map(s => `<tr data-id="${s.id}"><td>${esc(s.sigla)}</td><td>${esc(s.nome)}</td><td>${s.veiculos ?? ''}</td>
      <td>${esc((s.gestores || []).join(', '))}</td><td style="white-space:nowrap">
      <button class="btn sec peq" data-sa="editar">Editar</button>
      <button class="btn sec peq" data-sa="juntar">Juntar em outra</button></td></tr>`).join('');
    gen(`${cabGen('building', 'Secretarias')}
      <div class="tab-wrap" style="max-height:340px"><table class="lista-h"><thead><tr><th>Sigla</th><th>Nome</th><th>Veículos</th><th>Gestores</th><th></th></tr></thead>
      <tbody>${linhas}</tbody></table></div>
      <div class="form-linha" style="grid-template-columns:1fr 3fr auto"><div><label>Sigla</label><input type="text" id="scSigla"></div>
        <div><label>Nome</label><input type="text" id="scNome"></div><button class="btn verde" id="scNova"><i class="fa-solid fa-plus"></i> Criar</button></div>
      <div class="erro" id="scErro"></div>
      <div class="leg">Para mudar um veículo de secretaria use <b>Transferir</b> na ficha dele. Editar o nome leva todos os cadastros junto.</div>`);
    const erro = t => $('#scErro').textContent = t || '';
    $('#scNova').onclick = async () => {
      try { await post('/api/secretarias', {nome: $('#scNome').value, sigla: $('#scSigla').value}); abrirSecretarias(); } catch (e) { e.sessao ? falha(e) : erro(e.message); }
    };
    $$('#gen [data-sa]').forEach(b => b.onclick = async () => {
      const tr = b.closest('tr'), id = tr.dataset.id, atual = j.secretarias.find(s => String(s.id) === id);
      try {
        if (b.dataset.sa === 'editar') {
          const nome = prompt('Nome da secretaria:', atual.nome); if (!nome) return;
          const sigla = prompt('Sigla:', atual.sigla || '') ?? atual.sigla;
          await post('/api/secretarias/' + id, {nome, sigla});
        } else {
          const nome = prompt('Juntar "' + atual.nome + '" em qual secretaria? (digite o nome exato)\n' + j.secretarias.filter(s => s.id !== atual.id).map(s => s.nome).join('\n'));
          const destino = j.secretarias.find(s => s.nome === nome); if (!destino) { if (nome) erro('Secretaria de destino não encontrada.'); return; }
          if (!confirm(`Todos os cadastros de ${atual.nome} passam para ${destino.nome} e ${atual.nome} deixa de existir. Continuar?`)) return;
          await post(`/api/secretarias/${id}/juntar`, {destino: destino.id});
        }
        abrirSecretarias(); carregar();
      } catch (e) { e.sessao ? falha(e) : erro(e.message); }
    });
  } catch (e) { falha(e); }
}

/* ---------------------------------------------------------------- auditoria ---- */
let filtroAud = {de: '', ate: '', usuario: '', modulo: '', resultado: '', q: '', pagina: 1};
async function abrirAuditoria() {
  try {
    const qs = new URLSearchParams(Object.entries(filtroAud).filter(([, v]) => v !== '' && v !== null));
    const j = await api('/api/auditoria?' + qs);
    const linhas = j.registros.map(r => `<tr><td style="white-space:nowrap">${fmtData(r.em)}</td><td>${esc(r.usuario)}<br><small>${esc(r.matricula)}</small></td>
      <td>${esc(r.acao)}<br><small>${esc(r.modulo)}</small></td><td>${esc(r.alvo)}<br><small>${esc(r.detalhe)}</small></td>
      <td><span class="badge ${r.resultado === 'ok' ? 'b-concluido' : r.resultado === 'negado' ? 'b-pendente' : 'b-em_andamento'}">${esc(r.resultado)}</span>${r.erro ? '<br><small>' + esc(r.erro) + '</small>' : ''}</td>
      <td><small>${esc(r.ip)}<br>${esc(r.origem)}</small></td></tr>`).join('');
    gen(`${cabGen('clipboard-list', 'Auditoria')}
      <div class="filtros-aud">
        <div><label>De</label><input type="text" id="auDe" placeholder="AAAA-MM-DD" value="${esc(filtroAud.de)}"></div>
        <div><label>Até</label><input type="text" id="auAte" placeholder="AAAA-MM-DD" value="${esc(filtroAud.ate)}"></div>
        <div><label>Usuário</label><select id="auUsu"><option value="">Todos</option>${j.usuarios.map(u => `<option value="${esc(u.matricula)}" ${u.matricula === filtroAud.usuario ? 'selected' : ''}>${esc(u.nome)}</option>`).join('')}</select></div>
        <div><label>Módulo</label><select id="auMod"><option value="">Todos</option>${opcoes(j.modulos, filtroAud.modulo)}</select></div>
        <div><label>Resultado</label><select id="auRes"><option value="">Todos</option>${opcoes(['ok', 'negado', 'erro'], filtroAud.resultado)}</select></div>
        <div><label>Buscar</label><input type="text" id="auQ" value="${esc(filtroAud.q)}"></div></div>
      <div class="acoes" style="margin:0 0 10px;padding:0;border:0"><button class="btn" id="auGo"><i class="fa-solid fa-magnifying-glass"></i> Filtrar</button>
        <a class="btn sec" id="auCsv" href="/api/auditoria.csv?${qs}"><i class="fa-solid fa-file-export"></i> Exportar CSV</a>
        <span style="margin-left:auto;align-self:center">${j.total} registro(s) · página ${j.pagina} de ${j.paginas}
          <button class="btn sec peq" id="auAnt" ${j.pagina <= 1 ? 'disabled' : ''}>‹</button><button class="btn sec peq" id="auProx" ${j.pagina >= j.paginas ? 'disabled' : ''}>›</button></span></div>
      <div class="tab-wrap" style="max-height:480px"><table class="lista-h"><thead><tr><th>Quando</th><th>Quem</th><th>O que fez</th><th>Item</th><th>Resultado</th><th>Origem</th></tr></thead>
      <tbody>${linhas || '<tr><td colspan="6" class="vazio">Nada encontrado.</td></tr>'}</tbody></table></div>`);
    $('#auGo').onclick = () => {
      filtroAud = {de: $('#auDe').value.trim(), ate: $('#auAte').value.trim(), usuario: $('#auUsu').value, modulo: $('#auMod').value, resultado: $('#auRes').value, q: $('#auQ').value.trim(), pagina: 1};
      abrirAuditoria();
    };
    $('#auAnt').onclick = () => { filtroAud.pagina = j.pagina - 1; abrirAuditoria(); };
    $('#auProx').onclick = () => { filtroAud.pagina = j.pagina + 1; abrirAuditoria(); };
  } catch (e) { falha(e); }
}

/* ---------------------------------------------------------------- usuários ---- */
async function abrirUsuarios() {
  try {
    const j = await api('/api/usuarios');
    const perfil = id => j.perfis.find(p => p.id === id) || {};
    const linhas = j.usuarios.map(u => `<tr data-id="${u.id}"><td>${esc(u.nome)}</td><td>${esc(u.matricula)}</td>
      <td>${esc(nomePerfil(u.perfil))}${u.secretaria ? '<br><small>' + esc(u.secretaria) + '</small>' : ''}</td>
      <td>${u.ativo ? (u.tem_senha ? 'Ativo' : '<span style="color:#e65100">Sem senha</span>') : '<span style="color:#c62828">Desativado</span>'}</td>
      <td style="white-space:nowrap"><button class="btn sec peq" data-ua="senha"><i class="fa-solid fa-key"></i> Senha</button>
        <button class="btn sec peq" data-ua="acesso"><i class="fa-solid fa-user-shield"></i> Acesso</button>
        <button class="btn sec peq" data-ua="ativo" data-a="${u.ativo ? 0 : 1}"><i class="fa-solid fa-${u.ativo ? 'user-slash' : 'user-check'}"></i> ${u.ativo ? 'Desativar' : 'Ativar'}</button></td></tr>`).join('');
    const campoAcesso = (pref, atual) => `<div class="grade">
      <div><label>Perfil</label><select id="${pref}Perfil">${j.perfis.map(p => `<option value="${p.id}" ${p.id === atual.perfil ? 'selected' : ''}>${esc(p.nome)}</option>`).join('')}</select></div>
      <div id="${pref}BoxSec"><label>Secretaria</label><select id="${pref}Sec"><option value="">(todas)</option>${opcoes(j.secretarias, atual.secretaria)}</select></div>
      <div class="larg"><label>Módulos</label><div class="marcas" id="${pref}Mods">${j.modulos.map(m => `<label><input type="checkbox" value="${m.id}" ${(atual.modulos || []).includes(m.id) ? 'checked' : ''}> ${esc(m.nome)}</label>`).join('')}</div></div></div>`;
    const ligar = pref => {
      const aj = () => {
        const p = perfil($(`#${pref}Perfil`).value);
        $(`#${pref}BoxSec`).style.display = p.secretaria ? 'block' : 'none';
        const todos = p.id === 'admin';
        $$(`#${pref}Mods input`).forEach(c => { if (todos) c.checked = true; c.disabled = todos; });
      };
      $(`#${pref}Perfil`).onchange = () => { const p = perfil($(`#${pref}Perfil`).value); $$(`#${pref}Mods input`).forEach(c => c.checked = (p.modulos || []).includes(c.value)); aj(); };
      aj();
    };
    const lerAcesso = pref => ({perfil: $(`#${pref}Perfil`).value, secretaria: $(`#${pref}Sec`).value,
      modulos: $$(`#${pref}Mods input`).filter(c => c.checked).map(c => c.value)});
    gen(`${cabGen('users-gear', 'Usuários e perfis')}
      <div class="tab-wrap" style="max-height:300px"><table class="lista-h"><thead><tr><th>Nome</th><th>Matrícula</th><th>Perfil</th><th>Situação</th><th>Ações</th></tr></thead><tbody>${linhas}</tbody></table></div>
      <h3 style="color:var(--azul);margin:16px 0 0"><i class="fa-solid fa-user-plus"></i> Novo usuário</h3>
      <div class="grade"><div><label>Nome completo</label><input type="text" id="nuNome"></div><div><label>Matrícula</label><input type="text" id="nuMat"></div>
        <div><label>Senha inicial</label><input type="text" id="nuSenha" placeholder="mín. 4 caracteres"></div></div>
      ${campoAcesso('nu', {perfil: 'vistoriador', modulos: perfil('vistoriador').modulos})}
      <div class="acoes"><button class="btn verde" id="nuCriar"><i class="fa-solid fa-plus"></i> Criar</button></div>
      <div class="erro" id="usrErro"></div>
      <div class="leg"><span><b>Administrador:</b> tudo.</span><span><b>Vistoriador:</b> vistoria no aplicativo e relatórios.</span>
        <span><b>Gestor da Secretaria:</b> vê, confere e emite relatórios só da sua secretaria.</span><span><b>Consulta:</b> só relatórios.</span></div>`);
    ligar('nu');
    $('#nuCriar').onclick = async () => {
      try {
        await post('/api/usuarios', {nome: $('#nuNome').value, matricula: $('#nuMat').value, senha: $('#nuSenha').value, ...lerAcesso('nu')});
        abrirUsuarios();
      } catch (e) { e.sessao ? falha(e) : $('#usrErro').textContent = e.message; }
    };
    $$('#gen [data-ua]').forEach(b => b.onclick = async () => {
      const tr = b.closest('tr'), id = tr.dataset.id, nome = tr.children[0].textContent, acao = b.dataset.ua;
      const u = j.usuarios.find(x => String(x.id) === id);
      try {
        if (acao === 'senha') {
          const s = prompt(`Nova senha para ${nome} (mínimo 4 caracteres):`); if (!s) return;
          await post(`/api/usuarios/${id}/senha`, {senha: s});
        } else if (acao === 'ativo') {
          if (!confirm(`${b.dataset.a === '1' ? 'Ativar' : 'Desativar'} ${nome}?`)) return;
          await post(`/api/usuarios/${id}/ativo`, {ativo: b.dataset.a === '1'});
        } else {
          gen(`${cabGen('user-shield', 'Acesso de ' + esc(nome))}${campoAcesso('ac', u)}<div class="erro" id="acErro"></div>
            <div class="acoes"><button class="btn verde" id="acOk"><i class="fa-solid fa-check"></i> Salvar</button>
            <button class="btn sec" id="acVolta">Voltar</button></div>`);
          ligar('ac');
          $('#acVolta').onclick = abrirUsuarios;
          $('#acOk').onclick = async () => {
            try { await post(`/api/usuarios/${id}/acesso`, lerAcesso('ac')); abrirUsuarios(); } catch (e2) { e2.sessao ? falha(e2) : $('#acErro').textContent = e2.message; }
          };
          return;
        }
        abrirUsuarios();
      } catch (e) { e.sessao ? falha(e) : $('#usrErro').textContent = e.message; }
    });
  } catch (e) { falha(e); }
}

$('#bEnvios').onclick = abrirEnvios;
$('#bSecretarias').onclick = abrirSecretarias;
$('#bAuditoria').onclick = () => { filtroAud.pagina = 1; abrirAuditoria(); };
$('#bUsuarios').onclick = abrirUsuarios;
