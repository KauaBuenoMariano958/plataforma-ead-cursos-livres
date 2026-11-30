// Gera o PDF de uma entrega a partir do Markdown em docs/.
// Uso: node tools/gerar-pdf.js docs/01-modelo-conceitual.md entregas/Entrega1_ModeloConceitual.pdf "Entrega 1 — Modelo Conceitual (MER)"
// Requer Microsoft Edge (ou Chrome) e internet (carrega marked e mermaid do CDN).

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const [, , mdPath, pdfPath, titulo] = process.argv;
if (!mdPath || !pdfPath) {
  console.error('Uso: node tools/gerar-pdf.js <arquivo.md> <saida.pdf> "<título da capa>"');
  process.exit(1);
}

// <!-- incluir: caminho/arquivo.sql -->        troca pelo arquivo inteiro (relativo à raiz do projeto)
// <!-- incluir: caminho/arquivo.sql#nome -->   troca só pelo trecho entre as linhas
//                                              "-- [inicio: nome]" e "-- [fim: nome]"
const raiz = path.resolve(__dirname, '..');
function trecho(arq, nome) {
  const linhas = fs.readFileSync(path.join(raiz, arq), 'utf8').split(/\r?\n/);
  const ini = linhas.findIndex(l => l.trim() === `-- [inicio: ${nome}]`);
  const fim = linhas.findIndex(l => l.trim() === `-- [fim: ${nome}]`);
  if (ini < 0 || fim < ini) throw new Error(`Trecho "${nome}" não encontrado em ${arq}`);
  return linhas.slice(ini + 1, fim).join('\n');
}
const md = fs.readFileSync(mdPath, 'utf8').replace(
  /<!--\s*incluir:\s*([^\s#]+)(?:#(\S+))?\s*-->/g,
  (_, arq, nome) => '```sql\n' +
    (nome ? trecho(arq, nome) : fs.readFileSync(path.join(raiz, arq), 'utf8')).trimEnd() + '\n```'
);
const hoje = new Date().toLocaleDateString('pt-BR');

const html = `<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<title>${titulo || 'Entrega'}</title>
<style>
  @page { size: A4; margin: 18mm 16mm; }
  body { font-family: "Segoe UI", Arial, sans-serif; font-size: 10.5pt; line-height: 1.45; color: #1a1a1a; }
  .capa { height: 245mm; display: flex; flex-direction: column; justify-content: center; text-align: center; page-break-after: always; }
  .capa .inst { font-size: 12pt; color: #444; }
  .capa h1 { font-size: 24pt; border: none; margin: 40px 0 8px; }
  .capa h2 { font-size: 15pt; border: none; font-weight: 500; color: #333; margin: 0 0 60px; }
  .capa p { margin: 4px 0; }
  h1 { font-size: 18pt; border-bottom: 2px solid #2b5797; padding-bottom: 4px; }
  h2 { font-size: 14pt; color: #2b5797; margin-top: 22px; page-break-after: avoid; }
  h3 { font-size: 12pt; page-break-after: avoid; }
  table { border-collapse: collapse; width: 100%; margin: 10px 0; font-size: 9.5pt; page-break-inside: auto; }
  tr { page-break-inside: avoid; }
  th, td { border: 1px solid #bbb; padding: 4px 6px; vertical-align: top; text-align: left; }
  table.larga { font-size: 7.5pt; }
  td code, th code { overflow-wrap: anywhere; }
  table.larga th, table.larga td { padding: 3px 3px; overflow-wrap: anywhere; }
  th { background: #e8eef7; }
  code { font-family: Consolas, monospace; font-size: 9pt; background: #f3f3f3; padding: 0 3px; }
  pre { background: #f6f6f6; border: 1px solid #ddd; padding: 8px; font-size: 8.5pt; white-space: pre-wrap; page-break-inside: avoid; }
  pre code { background: none; padding: 0; }
  blockquote { border-left: 4px solid #2b5797; margin: 10px 0; padding: 4px 12px; background: #f4f7fb; }
  .mermaid { text-align: center; margin: 14px 0; page-break-inside: avoid; }
  .mermaid svg { max-width: 100% !important; height: auto; }
  a { color: #2b5797; text-decoration: none; }
</style></head>
<body>
<div class="capa">
  <div class="inst">Tecnologia em Análise e Desenvolvimento de Sistemas<br>Disciplina: Banco de Dados — Prof. Wagner</div>
  <h1>Plataforma EaD — Cursos Livres</h1>
  <h2>${titulo || ''}</h2>
  <p><strong>Grupo CaroninhaGold</strong></p>
  <p>Kauã Bueno Mariano · Murillo Catto · Murilo Ferreira</p>
  <p>&nbsp;</p>
  <p><strong>SGBD:</strong> PostgreSQL 16</p>
  <p>${hoje}</p>
</div>
<div id="conteudo"></div>
<script id="md" type="text/plain">${md.replace(/<\/script/gi, '<\\/script')}</script>
<script src="https://cdn.jsdelivr.net/npm/marked@12.0.2/marked.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/mermaid@11.4.1/dist/mermaid.min.js"></script>
<script>
  const renderer = new marked.Renderer();
  const codeOriginal = renderer.code.bind(renderer);
  renderer.code = (code, lang) => lang === 'mermaid'
    ? '<div class="mermaid">' + code.replace(/</g, '&lt;') + '</div>'
    : codeOriginal(code, lang);
  document.getElementById('conteudo').innerHTML =
    marked.parse(document.getElementById('md').textContent, { renderer });
  document.querySelectorAll('table').forEach(t => {
    if (t.rows[0] && t.rows[0].cells.length > 6) t.classList.add('larga');
  });
  mermaid.initialize({ startOnLoad: false, theme: 'neutral', securityLevel: 'loose', flowchart: { useMaxWidth: true } });
  mermaid.run();
</script>
</body></html>`;

const htmlPath = path.resolve(pdfPath.replace(/\.pdf$/i, '.html'));
fs.mkdirSync(path.dirname(htmlPath), { recursive: true });
fs.writeFileSync(htmlPath, html, 'utf8');

const navegadores = [
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
];
const nav = navegadores.find(fs.existsSync);
if (!nav) { console.error('Edge/Chrome não encontrado.'); process.exit(1); }

execFileSync(nav, [
  '--headless=new', '--disable-gpu', '--no-pdf-header-footer',
  '--virtual-time-budget=20000',
  `--print-to-pdf=${path.resolve(pdfPath)}`,
  'file:///' + htmlPath.replace(/\\/g, '/'),
], { stdio: 'inherit' });

fs.unlinkSync(htmlPath);
console.log('PDF gerado:', path.resolve(pdfPath));
