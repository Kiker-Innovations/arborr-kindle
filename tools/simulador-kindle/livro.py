"""Gera o EPUB de exemplo do simulador: trecho de "Dom Casmurro" (Machado de Assis, 1899 —
domínio público). Mesmo título/autor de um recurso "livro" da trilha de exemplo, para o plugin
sugerir o tópico. Uso: python3 livro.py <saída.epub>"""
import sys
import zipfile

CAPITULOS = [
    ("I — Do título", [
        "Uma noite destas, vindo da cidade para o Engenho Novo, encontrei no trem da Central um "
        "rapaz aqui do bairro, que eu conheço de vista e de chapéu. Cumprimentou-me, sentou-se ao "
        "pé de mim, falou da Lua e dos ministros, e acabou recitando-me versos.",
        "A viagem era curta, e os versos pode ser que não fossem inteiramente maus. Sucedeu, "
        "porém, que, como eu estava cansado, fechei os olhos três ou quatro vezes; tanto bastou "
        "para que ele interrompesse a leitura e metesse os versos no bolso.",
    ]),
    ("II — Do livro", [
        "Agora que expliquei o título, passo a escrever o livro. Antes disso, porém, digamos os "
        "motivos que me põem a pena na mão.",
        "O meu fim evidente era atar as duas pontas da vida, e restaurar na velhice a adolescência.",
    ]),
]


def xhtml(titulo, corpo):
    return f"""<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="pt-BR"><head><title>{titulo}</title></head>
<body>{corpo}</body></html>"""


def main(saida):
    # Data fixa nas entradas: o mesmo arquivo byte a byte em toda execução = o mesmo `docHash` do
    # KOReader = o mesmo livro no Arborr (senão cada rodada do simulador criaria um livro novo).
    def info(nome, metodo=zipfile.ZIP_DEFLATED):
        zi = zipfile.ZipInfo(nome, date_time=(2026, 1, 1, 0, 0, 0))
        zi.compress_type = metodo
        return zi

    with zipfile.ZipFile(saida, "w") as z:
        z.writestr(info("mimetype", zipfile.ZIP_STORED), "application/epub+zip")
        z.writestr(info("META-INF/container.xml"), """<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>""")
        itens, spine, nav = [], [], []
        for i, (titulo, paragrafos) in enumerate(CAPITULOS, 1):
            corpo = f"<h1>{titulo}</h1>" + "".join(f"<p>{p}</p>" for p in paragrafos)
            z.writestr(info(f"OEBPS/c{i}.xhtml"), xhtml(titulo, corpo))
            itens.append(f'<item id="c{i}" href="c{i}.xhtml" media-type="application/xhtml+xml"/>')
            spine.append(f'<itemref idref="c{i}"/>')
            nav.append(f'<navPoint id="n{i}" playOrder="{i}"><navLabel><text>{titulo}</text></navLabel>'
                       f'<content src="c{i}.xhtml"/></navPoint>')
        z.writestr(info("OEBPS/toc.ncx"), f"""<?xml version="1.0" encoding="utf-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head><meta name="dtb:uid" content="dom-casmurro"/></head>
<docTitle><text>Dom Casmurro</text></docTitle><navMap>{"".join(nav)}</navMap></ncx>""")
        z.writestr(info("OEBPS/content.opf"), f"""<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="uid">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="uid">dom-casmurro</dc:identifier>
<dc:title>Dom Casmurro</dc:title><dc:creator>Machado de Assis</dc:creator><dc:language>pt-BR</dc:language></metadata>
<manifest><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>{"".join(itens)}</manifest>
<spine toc="ncx">{"".join(spine)}</spine></package>""")


if __name__ == "__main__":
    main(sys.argv[1])
