"""
Estructura de datos para gestión de flujo de firmas de documentos.

Este módulo define las clases principales para manejar:
- Documentos en proceso de firma
- Flujos de trabajo preestablecidos
- Etapas de firma y derivaciones
- Bandejas de entrada/salida por usuario
- Almacenamiento XML en cada etapa
- Publicación final con invariabilidad
"""

from enum import Enum
from datetime import datetime
from typing import List, Dict, Optional, Any
from dataclasses import dataclass, field
import hashlib
import uuid


class EstadoDocumento(Enum):
    """Estados posibles de un documento en el flujo de firmas."""
    BORRADOR = "borrador"
    EN_FIRMA = "en_firma"
    PENDIENTE_FIRMA = "pendiente_firma"
    FIRMADO_PARCIAL = "firmado_parcial"
    FIRMADO_COMPLETO = "firmado_completo"
    PUBLICADO = "publicado"
    RECHAZADO = "rechazado"
    CANCELADO = "cancelado"


class TipoAccion(Enum):
    """Tipos de acción que se pueden realizar en una etapa."""
    FIRMAR = "firmar"
    REVISAR = "revisar"
    APROBAR = "aprobar"
    DERIVAR = "derivar"
    RECHAZAR = "rechazar"


@dataclass
class Usuario:
    """Representa un usuario en el sistema de firmas."""
    id: str
    nombre: str
    email: str
    rol: str
    activo: bool = True
    
    def __hash__(self):
        return hash(self.id)


@dataclass
class FirmaDigital:
    """Representa una firma digital aplicada a un documento."""
    id: str
    usuario_id: str
    usuario_nombre: str
    fecha_firma: datetime
    certificado: str  # Ruta o identificador del certificado
    hash_documento: str  # Hash del documento al momento de firmar
    signature_value: str  # Valor de la firma
    razon: str = ""
    
    @staticmethod
    def generar_hash_documento(contenido_xml: str) -> str:
        """Genera un hash SHA-256 del contenido del documento."""
        return hashlib.sha256(contenido_xml.encode('utf-8')).hexdigest()


@dataclass
class EtapaFlujo:
    """Representa una etapa en el flujo de firmas."""
    id: str
    nombre: str
    orden: int
    tipo_accion: TipoAccion
    usuarios_asignados: List[str]  # IDs de usuarios
    requerida: bool = True  # Si es False, puede ser saltada
    tiempo_limite_dias: Optional[int] = None
    instrucciones: str = ""
    
    def siguiente_etapa(self, flujo: 'FlujoFirma') -> Optional['EtapaFlujo']:
        """Obtiene la siguiente etapa en el flujo."""
        if self.orden < len(flujo.etapas):
            return flujo.etapas[self.orden]
        return None


@dataclass
class FlujoFirma:
    """Define el flujo preestablecido de firmas para un tipo de documento."""
    id: str
    nombre: str
    descripcion: str
    etapas: List[EtapaFlujo]
    activo: bool = True
    creado_en: datetime = field(default_factory=datetime.now)
    
    def obtener_etapa_actual(self, indice: int) -> Optional[EtapaFlujo]:
        """Obtiene la etapa actual basada en el índice."""
        if 0 <= indice < len(self.etapas):
            return self.etapas[indice]
        return None
    
    def es_flujo_completo(self, indice_etapa: int) -> bool:
        """Verifica si se han completado todas las etapas."""
        return indice_etapa >= len(self.etapas)


@dataclass
class HistorialEtapa:
    """Registro histórico de una etapa completada."""
    etapa_id: str
    etapa_nombre: str
    usuario_id: str
    usuario_nombre: str
    fecha_inicio: datetime
    fecha_fin: datetime
    accion_realizada: TipoAccion
    xml_entrada: str  # XML recibido en esta etapa
    xml_salida: str  # XML generado al salir de esta etapa
    observaciones: str = ""
    rechazado: bool = False
    motivo_rechazo: str = ""


@dataclass
class Documento:
    """Representa un documento en el sistema de gestión de firmas."""
    id: str
    titulo: str
    descripcion: str
    tipo_documento: str
    flujo_asignado: FlujoFirma
    estado: EstadoDocumento = EstadoDocumento.BORRADOR
    etapa_actual: int = 0  # Índice de la etapa actual
    contenido_xml: str = ""
    ruta_pdf_publicado: Optional[str] = None
    hash_documento: str = ""
    creado_en: datetime = field(default_factory=datetime.now)
    publicado_en: Optional[datetime] = None
    historial_etapas: List[HistorialEtapa] = field(default_factory=list)
    firmas: List[FirmaDigital] = field(default_factory=list)
    metadata: Dict[str, Any] = field(default_factory=dict)
    
    def calcular_hash(self) -> str:
        """Calcula el hash del contenido XML actual."""
        return hashlib.sha256(self.contenido_xml.encode('utf-8')).hexdigest()
    
    def agregar_firma(self, firma: FirmaDigital):
        """Agrega una firma al documento."""
        self.firmas.append(firma)
    
    def actualizar_contenido_xml(self, nuevo_xml: str):
        """Actualiza el contenido XML y recalcula el hash."""
        self.contenido_xml = nuevo_xml
        self.hash_documento = self.calcular_hash()
    
    def es_invariable(self) -> bool:
        """Verifica si el documento está en estado inmutable (publicado)."""
        return self.estado == EstadoDocumento.PUBLICADO


@dataclass
class TareaPendiente:
    """Representa una tarea pendiente en la bandeja de entrada de un usuario."""
    id: str
    documento_id: str
    documento_titulo: str
    etapa_id: str
    etapa_nombre: str
    usuario_asignado: str
    fecha_asignacion: datetime
    fecha_limite: Optional[datetime] = None
    prioridad: str = "normal"  # normal, alta, urgente
    leido: bool = False
    
    def marcar_leido(self):
        """Marca la tarea como leída."""
        self.leido = True


@dataclass
class TareaCompletada:
    """Representa una tarea completada en la bandeja de firmados."""
    id: str
    documento_id: str
    documento_titulo: str
    etapa_id: str
    etapa_nombre: str
    usuario_id: str
    fecha_completado: datetime
    accion_realizada: TipoAccion
    resultado: str  # exitoso, rechazado, etc.


class BandejaEntrada:
    """Gestiona la bandeja de entrada de documentos por firmar para cada usuario."""
    
    def __init__(self):
        self.tareas_pendientes: Dict[str, List[TareaPendiente]] = {}  # usuario_id -> lista de tareas
    
    def agregar_tarea(self, tarea: TareaPendiente):
        """Agrega una tarea a la bandeja de entrada del usuario."""
        if tarea.usuario_asignado not in self.tareas_pendientes:
            self.tareas_pendientes[tarea.usuario_asignado] = []
        self.tareas_pendientes[tarea.usuario_asignado].append(tarea)
    
    def obtener_tareas_usuario(self, usuario_id: str) -> List[TareaPendiente]:
        """Obtiene todas las tareas pendientes de un usuario."""
        return self.tareas_pendientes.get(usuario_id, [])
    
    def obtener_tareas_no_leidas(self, usuario_id: str) -> List[TareaPendiente]:
        """Obtiene las tareas no leídas de un usuario."""
        return [t for t in self.tareas_pendientes.get(usuario_id, []) if not t.leido]
    
    def eliminar_tarea(self, tarea_id: str, usuario_id: str):
        """Elimina una tarea de la bandeja después de ser completada."""
        if usuario_id in self.tareas_pendientes:
            self.tareas_pendientes[usuario_id] = [
                t for t in self.tareas_pendientes[usuario_id] if t.id != tarea_id
            ]
    
    def contar_pendientes(self, usuario_id: str) -> int:
        """Cuenta el número de tareas pendientes para un usuario."""
        return len(self.tareas_pendientes.get(usuario_id, []))


class BandejaSalida:
    """Gestiona la bandeja de documentos firmados/completados por cada usuario."""
    
    def __init__(self):
        self.tareas_completadas: Dict[str, List[TareaCompletada]] = {}  # usuario_id -> lista de tareas
    
    def agregar_tarea(self, tarea: TareaCompletada):
        """Agrega una tarea completada a la bandeja de salida del usuario."""
        if tarea.usuario_id not in self.tareas_completadas:
            self.tareas_completadas[tarea.usuario_id] = []
        self.tareas_completadas[tarea.usuario_id].append(tarea)
    
    def obtener_tareas_usuario(self, usuario_id: str) -> List[TareaCompletada]:
        """Obtiene todas las tareas completadas de un usuario."""
        return self.tareas_completadas.get(usuario_id, [])
    
    def obtener_por_documento(self, usuario_id: str, documento_id: str) -> List[TareaCompletada]:
        """Obtiene tareas completadas filtradas por documento."""
        return [
            t for t in self.tareas_completadas.get(usuario_id, [])
            if t.documento_id == documento_id
        ]


class GestorFlujoFirmas:
    """
    Gestor principal del flujo de firmas de documentos.
    
    Coordina:
    - Creación y configuración de flujos
    - Movimiento de documentos entre etapas
    - Gestión de bandejas de entrada/salida
    - Firmas digitales
    - Publicación final de documentos
    """
    
    def __init__(self):
        self.flujos: Dict[str, FlujoFirma] = {}
        self.documentos: Dict[str, Documento] = {}
        self.usuarios: Dict[str, Usuario] = {}
        self.bandeja_entrada = BandejaEntrada()
        self.bandeja_salida = BandejaSalida()
    
    def registrar_usuario(self, usuario: Usuario):
        """Registra un usuario en el sistema."""
        self.usuarios[usuario.id] = usuario
    
    def registrar_flujo(self, flujo: FlujoFirma):
        """Registra un nuevo flujo de firmas."""
        self.flujos[flujo.id] = flujo
    
    def crear_documento(self, titulo: str, descripcion: str, tipo_documento: str, 
                       flujo_id: str, contenido_xml: str) -> Documento:
        """Crea un nuevo documento y lo asigna a un flujo."""
        if flujo_id not in self.flujos:
            raise ValueError(f"El flujo {flujo_id} no existe")
        
        doc_id = str(uuid.uuid4())
        flujo = self.flujos[flujo_id]
        
        documento = Documento(
            id=doc_id,
            titulo=titulo,
            descripcion=descripcion,
            tipo_documento=tipo_documento,
            flujo_asignado=flujo,
            contenido_xml=contenido_xml,
            estado=EstadoDocumento.EN_FIRMA
        )
        
        documento.actualizar_contenido_xml(contenido_xml)
        self.documentos[doc_id] = documento
        
        # Asignar primera tarea a los usuarios de la primera etapa
        self._asignar_tarea_etapa(documento, 0)
        
        return documento
    
    def _asignar_tarea_etapa(self, documento: Documento, indice_etapa: int):
        """Asigna tareas a los usuarios de una etapa específica."""
        etapa = documento.flujo_asignado.obtener_etapa_actual(indice_etapa)
        if not etapa:
            return
        
        for usuario_id in etapa.usuarios_asignados:
            tarea = TareaPendiente(
                id=str(uuid.uuid4()),
                documento_id=documento.id,
                documento_titulo=documento.titulo,
                etapa_id=etapa.id,
                etapa_nombre=etapa.nombre,
                usuario_asignado=usuario_id,
                fecha_asignacion=datetime.now(),
                fecha_limite=self._calcular_fecha_limite(etapa),
                prioridad=self._determinar_prioridad(documento, indice_etapa)
            )
            self.bandeja_entrada.agregar_tarea(tarea)
    
    def _calcular_fecha_limite(self, etapa: EtapaFlujo) -> Optional[datetime]:
        """Calcula la fecha límite para una etapa."""
        if etapa.tiempo_limite_dias:
            from datetime import timedelta
            return datetime.now() + timedelta(days=etapa.tiempo_limite_dias)
        return None
    
    def _determinar_prioridad(self, documento: Documento, indice_etapa: int) -> str:
        """Determina la prioridad de la tarea según criterios configurables."""
        # Lógica personalizable según necesidades
        if indice_etapa == len(documento.flujo_asignado.etapas) - 1:
            return "alta"  # Última etapa tiene prioridad alta
        return "normal"
    
    def firmar_documento(self, documento_id: str, usuario_id: str, 
                        certificado: str, signature_value: str, 
                        razon: str = "", nuevo_xml: Optional[str] = None) -> bool:
        """
        Procesa la firma de un documento por un usuario.
        
        Returns:
            bool: True si la firma fue exitosa, False otherwise
        """
        if documento_id not in self.documentos:
            raise ValueError(f"Documento {documento_id} no existe")
        
        documento = self.documentos[documento_id]
        
        if documento.es_invariable():
            raise ValueError("No se puede firmar un documento publicado")
        
        # Verificar que el usuario tiene una tarea pendiente para este documento
        tareas_usuario = self.bandeja_entrada.obtener_tareas_usuario(usuario_id)
        tarea_documento = next(
            (t for t in tareas_usuario if t.documento_id == documento_id), 
            None
        )
        
        if not tarea_documento:
            raise ValueError("El usuario no tiene este documento en su bandeja de entrada")
        
        # Obtener etapa actual
        etapa_actual = documento.flujo_asignado.obtener_etapa_actual(documento.etapa_actual)
        if not etapa_actual or usuario_id not in etapa_actual.usuarios_asignados:
            raise ValueError("El usuario no está asignado a la etapa actual")
        
        # Crear firma digital
        firma = FirmaDigital(
            id=str(uuid.uuid4()),
            usuario_id=usuario_id,
            usuario_nombre=self.usuarios[usuario_id].nombre if usuario_id in self.usuarios else "Desconocido",
            fecha_firma=datetime.now(),
            certificado=certificado,
            hash_documento=documento.hash_documento,
            signature_value=signature_value,
            razon=razon
        )
        
        # Actualizar contenido XML si se proporciona uno nuevo
        if nuevo_xml:
            documento.actualizar_contenido_xml(nuevo_xml)
        
        documento.agregar_firma(firma)
        
        # Registrar historial de etapa
        historial = HistorialEtapa(
            etapa_id=etapa_actual.id,
            etapa_nombre=etapa_actual.nombre,
            usuario_id=usuario_id,
            usuario_nombre=firma.usuario_nombre,
            fecha_inicio=tarea_documento.fecha_asignacion,
            fecha_fin=datetime.now(),
            accion_realizada=etapa_actual.tipo_accion,
            xml_entrada=documento.contenido_xml,
            xml_salida=nuevo_xml or documento.contenido_xml
        )
        documento.historial_etapas.append(historial)
        
        # Mover tarea de bandeja de entrada a bandeja de salida
        self.bandeja_entrada.eliminar_tarea(tarea_documento.id, usuario_id)
        
        tarea_completada = TareaCompletada(
            id=str(uuid.uuid4()),
            documento_id=documento.id,
            documento_titulo=documento.titulo,
            etapa_id=etapa_actual.id,
            etapa_nombre=etapa_actual.nombre,
            usuario_id=usuario_id,
            fecha_completado=datetime.now(),
            accion_realizada=etapa_actual.tipo_accion,
            resultado="exitoso"
        )
        self.bandeja_salida.agregar_tarea(tarea_completada)
        
        # Avanzar a siguiente etapa
        documento.etapa_actual += 1
        
        # Verificar si se completó el flujo
        if documento.flujo_asignado.es_flujo_completo(documento.etapa_actual):
            self._completar_flujo(documento)
        else:
            documento.estado = EstadoDocumento.FIRMADO_PARCIAL
            # Asignar siguiente etapa
            self._asignar_tarea_etapa(documento, documento.etapa_actual)
        
        return True
    
    def _completar_flujo(self, documento: Documento):
        """Completa el flujo de firmas y prepara para publicación."""
        documento.estado = EstadoDocumento.FIRMADO_COMPLETO
    
    def publicar_documento(self, documento_id: str, ruta_pdf: str) -> bool:
        """
        Publica un documento completado, haciéndolo invariable.
        
        Args:
            documento_id: ID del documento a publicar
            ruta_pdf: Ruta donde se almacenará el PDF generado
            
        Returns:
            bool: True si la publicación fue exitosa
        """
        if documento_id not in self.documentos:
            raise ValueError(f"Documento {documento_id} no existe")
        
        documento = self.documentos[documento_id]
        
        if documento.estado != EstadoDocumento.FIRMADO_COMPLETO:
            raise ValueError(
                f"No se puede publicar un documento en estado {documento.estado.value}. "
                "Debe estar completamente firmado."
            )
        
        # Establecer estado publicado
        documento.estado = EstadoDocumento.PUBLICADO
        documento.ruta_pdf_publicado = ruta_pdf
        documento.publicado_en = datetime.now()
        
        # Generar XML final firmado que incluye todas las firmas y referencia al PDF
        xml_final = self._generar_xml_final(documento, ruta_pdf)
        documento.actualizar_contenido_xml(xml_final)
        
        return True
    
    def _generar_xml_final(self, documento: Documento, ruta_pdf: str) -> str:
        """Genera el XML final firmado con referencia al PDF publicado."""
        # Construir XML con todas las firmas y metadatos de publicación
        firmas_xml = "\n".join([
            f"""
            <firma>
                <id>{firma.id}</id>
                <usuario_id>{firma.usuario_id}</usuario_id>
                <usuario_nombre>{firma.usuario_nombre}</usuario_nombre>
                <fecha_firma>{firma.fecha_firma.isoformat()}</fecha_firma>
                <certificado>{firma.certificado}</certificado>
                <hash_documento>{firma.hash_documento}</hash_documento>
                <signature_value>{firma.signature_value}</signature_value>
                <razon>{firma.razon}</razon>
            </firma>
            """ for firma in documento.firmas
        ])
        
        xml_final = f"""<?xml version="1.0" encoding="UTF-8"?>
<documento_firmado>
    <metadata>
        <id>{documento.id}</id>
        <titulo>{documento.titulo}</titulo>
        <tipo>{documento.tipo_documento}</tipo>
        <estado>{documento.estado.value}</estado>
        <creado_en>{documento.creado_en.isoformat()}</creado_en>
        <publicado_en>{documento.publicado_en.isoformat() if documento.publicado_en else ''}</publicado_en>
        <hash_final>{documento.hash_documento}</hash_final>
    </metadata>
    <ruta_pdf_publicado>{ruta_pdf}</ruta_pdf_publicado>
    <contenido_original>
        {documento.contenido_xml}
    </contenido_original>
    <firmas>
        {firmas_xml}
    </firmas>
    <historial>
        {''.join([
            f"""
        <etapa>
            <nombre>{h.etapa_nombre}</nombre>
            <usuario>{h.usuario_nombre}</usuario>
            <fecha_fin>{h.fecha_fin.isoformat()}</fecha_fin>
            <accion>{h.accion_realizada.value}</accion>
        </etapa>
        """ for h in documento.historial_etapas
        ])}
    </historial>
</documento_firmado>
"""
        return xml_final
    
    def rechazar_documento(self, documento_id: str, usuario_id: str, 
                          motivo: str) -> bool:
        """Rechaza un documento en proceso de firma."""
        if documento_id not in self.documentos:
            raise ValueError(f"Documento {documento_id} no existe")
        
        documento = self.documentos[documento_id]
        
        if documento.es_invariable():
            raise ValueError("No se puede rechazar un documento publicado")
        
        # Encontrar tarea pendiente
        tareas_usuario = self.bandeja_entrada.obtener_tareas_usuario(usuario_id)
        tarea_documento = next(
            (t for t in tareas_usuario if t.documento_id == documento_id), 
            None
        )
        
        if not tarea_documento:
            raise ValueError("El usuario no tiene este documento en su bandeja de entrada")
        
        # Actualizar estado
        documento.estado = EstadoDocumento.RECHAZADO
        
        # Registrar en historial
        etapa_actual = documento.flujo_asignado.obtener_etapa_actual(documento.etapa_actual)
        historial = HistorialEtapa(
            etapa_id=etapa_actual.id if etapa_actual else "",
            etapa_nombre=etapa_actual.nombre if etapa_actual else "",
            usuario_id=usuario_id,
            usuario_nombre=self.usuarios[usuario_id].nombre if usuario_id in self.usuarios else "Desconocido",
            fecha_inicio=tarea_documento.fecha_asignacion,
            fecha_fin=datetime.now(),
            accion_realizada=TipoAccion.RECHAZAR,
            xml_entrada=documento.contenido_xml,
            xml_salida=documento.contenido_xml,
            rechazado=True,
            motivo_rechazo=motivo
        )
        documento.historial_etapas.append(historial)
        
        # Mover tarea a bandeja de salida
        self.bandeja_entrada.eliminar_tarea(tarea_documento.id, usuario_id)
        
        tarea_completada = TareaCompletada(
            id=str(uuid.uuid4()),
            documento_id=documento.id,
            documento_titulo=documento.titulo,
            etapa_id=etapa_actual.id if etapa_actual else "",
            etapa_nombre=etapa_actual.nombre if etapa_actual else "",
            usuario_id=usuario_id,
            fecha_completado=datetime.now(),
            accion_realizada=TipoAccion.RECHAZAR,
            resultado="rechazado"
        )
        self.bandeja_salida.agregar_tarea(tarea_completada)
        
        return True
    
    def obtener_documento(self, documento_id: str) -> Optional[Documento]:
        """Obtiene un documento por su ID."""
        return self.documentos.get(documento_id)
    
    def obtener_documentos_por_estado(self, estado: EstadoDocumento) -> List[Documento]:
        """Obtiene todos los documentos en un estado específico."""
        return [d for d in self.documentos.values() if d.estado == estado]
    
    def obtener_historial_completo(self, documento_id: str) -> List[HistorialEtapa]:
        """Obtiene el historial completo de un documento."""
        if documento_id not in self.documentos:
            return []
        return self.documentos[documento_id].historial_etapas


# Ejemplo de uso
if __name__ == "__main__":
    # Inicializar gestor
    gestor = GestorFlujoFirmas()
    
    # Crear usuarios
    usuario1 = Usuario(id="u1", nombre="Juan Pérez", email="juan@empresa.com", rol="gerente")
    usuario2 = Usuario(id="u2", nombre="María García", email="maria@empresa.com", rol="supervisor")
    usuario3 = Usuario(id="u3", nombre="Carlos López", email="carlos@empresa.com", rol="director")
    
    gestor.registrar_usuario(usuario1)
    gestor.registrar_usuario(usuario2)
    gestor.registrar_usuario(usuario3)
    
    # Crear flujo de firmas
    etapas = [
        EtapaFlujo(
            id="e1", nombre="Revisión Inicial", orden=1,
            tipo_accion=TipoAccion.REVISAR,
            usuarios_asignados=["u1"],
            tiempo_limite_dias=3,
            instrucciones="Revisar contenido del documento"
        ),
        EtapaFlujo(
            id="e2", nombre="Aprobación Supervisión", orden=2,
            tipo_accion=TipoAccion.APROBAR,
            usuarios_asignados=["u2"],
            tiempo_limite_dias=2,
            instrucciones="Aprobar documento para firma final"
        ),
        EtapaFlujo(
            id="e3", nombre="Firma Dirección", orden=3,
            tipo_accion=TipoAccion.FIRMAR,
            usuarios_asignados=["u3"],
            requerida=True,
            instrucciones="Firma final del director"
        )
    ]
    
    flujo = FlujoFirma(
        id="f1",
        nombre="Flujo Aprobación Estándar",
        descripcion="Flujo de 3 etapas para documentos estándar",
        etapas=etapas
    )
    
    gestor.registrar_flujo(flujo)
    
    # Crear documento inicial
    xml_inicial = """<?xml version="1.0" encoding="UTF-8"?>
<documento>
    <contenido>
        <titulo>Contrato de Servicios</titulo>
        <cuerpo>Este es el contenido del contrato...</cuerpo>
    </contenido>
</documento>
"""
    
    documento = gestor.crear_documento(
        titulo="Contrato de Servicios 2024",
        descripcion="Contrato anual de servicios",
        tipo_documento="contrato",
        flujo_id="f1",
        contenido_xml=xml_inicial
    )
    
    print(f"Documento creado: {documento.titulo}")
    print(f"Estado: {documento.estado.value}")
    print(f"Etapa actual: {documento.etapa_actual}")
    
    # Ver bandeja de entrada del usuario 1
    tareas_u1 = gestor.bandeja_entrada.obtener_tareas_usuario("u1")
    print(f"\nTareas pendientes para {usuario1.nombre}: {len(tareas_u1)}")
    
    # Simular firma del usuario 1
    gestor.firmar_documento(
        documento_id=documento.id,
        usuario_id="u1",
        certificado="cert_u1_2024",
        signature_value="sig_value_abc123",
        razon="Revisado y aprobado"
    )
    
    print(f"\nDespués de firma de {usuario1.nombre}:")
    print(f"Estado: {documento.estado.value}")
    print(f"Etapa actual: {documento.etapa_actual}")
    
    # Ver bandeja de entrada del usuario 2
    tareas_u2 = gestor.bandeja_entrada.obtener_tareas_usuario("u2")
    print(f"\nTareas pendientes para {usuario2.nombre}: {len(tareas_u2)}")
    
    # Simular firma del usuario 2
    gestor.firmar_documento(
        documento_id=documento.id,
        usuario_id="u2",
        certificado="cert_u2_2024",
        signature_value="sig_value_def456",
        razon="Supervisión aprobada"
    )
    
    # Simular firma del usuario 3 (última etapa)
    gestor.firmar_documento(
        documento_id=documento.id,
        usuario_id="u3",
        certificado="cert_u3_2024",
        signature_value="sig_value_ghi789",
        razon="Aprobado por dirección"
    )
    
    print(f"\nDespués de completar todas las firmas:")
    print(f"Estado: {documento.estado.value}")
    print(f"Número de firmas: {len(documento.firmas)}")
    
    # Publicar documento
    gestor.publicar_documento(
        documento_id=documento.id,
        ruta_pdf="/documentos/publicados/contrato_2024.pdf"
    )
    
    print(f"\nDespués de publicación:")
    print(f"Estado: {documento.estado.value}")
    print(f"Ruta PDF: {documento.ruta_pdf_publicado}")
    print(f"¿Es invariable? {documento.es_invariable()}")
    
    # Mostrar XML final
    print("\n=== XML Final Publicado ===")
    print(documento.contenido_xml[:500] + "...")
