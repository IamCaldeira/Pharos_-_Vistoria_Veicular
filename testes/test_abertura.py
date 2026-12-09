import io
import unittest
from unittest import mock

from pharos import abertura as marca


class Tela(io.StringIO):
    encoding = "utf-8"

    def isatty(self):
        return True


class TesteAbertura(unittest.TestCase):
    def test_marca_completa_tem_nome_slogan_e_lema(self):
        linhas = marca.linhas(cor=False)
        self.assertEqual(len(linhas), marca.ALTURA)
        texto = "\n".join(linhas)
        self.assertIn(marca.SLOGAN, texto)
        self.assertIn(marca.LEMA, texto)
        self.assertLessEqual(max(len(l) for l in linhas), marca.LARGURA + 2)

    def test_inicio_da_animacao_esta_vazio(self):
        self.assertEqual("".join(marca.linhas(-1, cor=False)).strip(), "")

    def test_animacao_termina_restaurando_cursor_e_cor(self):
        tela = Tela()
        with mock.patch.object(marca, "_ativar_cores", return_value=True), \
                mock.patch.object(marca.time, "sleep"), \
                mock.patch.object(marca.shutil, "get_terminal_size", return_value=mock.Mock(columns=120)), \
                mock.patch.dict("os.environ", {}, clear=False):
            marca.os.environ.pop("PHAROS_SEM_ANIMACAO", None)
            marca.mostrar(tela)
        saida = tela.getvalue()
        self.assertIn("\x1b[?25l", saida)
        self.assertTrue(saida.rstrip("\n").endswith("\x1b[0m\x1b[?25h"))
        self.assertIn("comprovar.", saida)

    def test_janela_estreita_mostra_texto_simples(self):
        tela = Tela()
        with mock.patch.object(marca.shutil, "get_terminal_size", return_value=mock.Mock(columns=80)):
            marca.mostrar(tela)
        self.assertIn("PHAROS - O farol do patrimônio público", tela.getvalue())
        self.assertNotIn("\x1b", tela.getvalue())


if __name__ == "__main__":
    unittest.main()
