export const metadata = { title: 'POS Admin' };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="nl">
      <body
        style={{
          fontFamily: 'system-ui, sans-serif',
          margin: 0,
          background: '#f5f6f8',
          color: '#1a1a1a',
        }}
      >
        {children}
      </body>
    </html>
  );
}
