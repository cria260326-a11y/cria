// Pagina provvisoria della radice del sito: solo la scritta «Under construction».
// Il sito di prova sta su /test.
const UnderConstruction = () => (
  <main style={{ minHeight: '100vh', margin: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'linear-gradient(180deg, #0b1d3a 0%, #14305e 100%)', padding: 24 }}>
    <h1 style={{ margin: 0, color: '#fff', fontFamily: 'Georgia, "Times New Roman", serif', fontWeight: 400, fontSize: 'clamp(28px, 6vw, 56px)', letterSpacing: '0.02em', textAlign: 'center' }}>
      Under construction
    </h1>
  </main>
);

export default UnderConstruction;
