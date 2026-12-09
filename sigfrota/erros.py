class RotaErro(Exception):
    """Erro que vira resposta JSON {ok: false, erro} com o código HTTP indicado."""

    def __init__(self, msg, codigo=400):
        super().__init__(msg)
        self.codigo = codigo
