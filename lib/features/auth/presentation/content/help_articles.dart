typedef HelpArticle = ({String question, String answer});

const HelpArticle supportArticle = (
  question: '¿Cómo contacto a soporte?',
  answer:
      'Escríbenos a myanimalrecord@gmail.com y te responderemos lo antes posible.',
);

const helpArticles = <HelpArticle>[
  (
    question: '¿Cómo recupero mi contraseña?',
    answer:
        'En la pantalla de inicio de sesión, toca "¿Olvidaste tu contraseña?" e ingresa tu correo. Te enviaremos un enlace para crear una nueva. Si te registraste con Google o Apple, no necesitas contraseña: ingresa con esa misma opción.',
  ),
  (
    question: '¿Puedo tener otro tipo de perfil?',
    answer:
        'Por ahora Animal Record está disponible para propietarios. Muy pronto llegarán los perfiles de veterinario, estudiante y laboratorio, que podrás activar desde tu misma cuenta.',
  ),
  (
    question: '¿Cómo actualizo mi foto, nombre o datos de contacto?',
    answer:
        'Toca tu foto en la pantalla de Inicio para ir a tu perfil y editar tu información.',
  ),
  (
    question: '¿Puedo usar mi cuenta en otro celular?',
    answer:
        'Sí. Inicia sesión con el mismo correo, Google o Apple y encontrarás todos tus animales y documentos.',
  ),
  (
    question: '¿Cómo elimino mi cuenta?',
    answer:
        'En tu perfil, entra a Ajustes y selecciona "Eliminar cuenta". Antes de hacerlo, transfiere los animales cuya historia quieras conservar: al eliminar la cuenta se borra toda la información que no hayas transferido.',
  ),
  (
    question: '¿Cómo agrego un animal?',
    answer:
        'En Inicio, toca "+ Animal", elige la especie e ingresa sus datos básicos. Con eso ya queda creado su perfil, con un código Animal Record único. Puedes completar el resto de su información en cualquier momento.',
  ),
  (
    question: '¿Puedo registrar varios animales a la vez?',
    answer:
        'No. Los animales se registran uno por uno. En Inicio, toca "+ Animal", elige la especie, ingresa los datos básicos y guarda el registro. Repite esos pasos con cada animal que quieras agregar.',
  ),
  (
    question: '¿Hay un límite de animales?',
    answer:
        'Puedes empezar gratis y registrar tus animales desde el primer día. Las condiciones de cada plan estarán disponibles en la app.',
  ),
  (
    question: '¿Cómo transfiero un animal a otro propietario?',
    answer:
        'En el perfil del animal, toca "Transferir" y selecciona al nuevo propietario. Él recibirá la solicitud y deberá aceptarla dentro de 5 días. Si no la acepta, el animal permanece en tu cuenta.',
  ),
  (
    question: '¿Qué pasa cuando el nuevo propietario acepta?',
    answer:
        'El animal pasa a su cuenta con toda su historia: documentos, vacunas, peso y genealogía. Desde ese momento él es el propietario y quien toma las decisiones. Tú quedas registrado en la historia del animal como propietario anterior.',
  ),
  (
    question: '¿Qué significa inactivar un animal?',
    answer:
        'Inactivar un animal lo retira de tu lista de animales activos, por ejemplo cuando fallece o deja de estar a tu cargo. Su historia no se borra. Esta acción es irreversible.',
  ),
  (
    question: '¿Cómo funciona la genealogía?',
    answer:
        'En el perfil de cada animal puedes registrar a su madre y a su padre. Si los padres están registrados en Animal Record, en tu cuenta o en la de otro propietario, puedes enlazarlos para que la genealogía quede conectada. Si no lo están, como un toro cuyo semen compraste, puedes registrar sus datos de referencia: nombre, raza y número de registro de la asociación.\n\nPara enlazar a un padre de otro propietario, abre «Genealogía», selecciona el parentesco y toca «Buscar ID». Ingresa el código Animal Record del padre, selecciónalo y envía la solicitud. El vínculo queda pendiente hasta que su propietario la acepte.',
  ),
  (
    question: '¿Qué documentos puedo subir?',
    answer:
        'Historias clínicas, exámenes, fórmulas, certificados e imágenes como radiografías, incluso documentos escritos a mano. Puedes subirlos como foto, como PDF o desde un archivo recibido por WhatsApp o correo.\n\nDesde Archivos se admiten PDF, PNG, JPG, JPEG, TIF y TIFF. Si tienes una foto HEIC de iPhone, selecciónala desde Fotos para que la app la convierta a JPEG.',
  ),
  (
    question: '¿Cómo me ayuda la inteligencia artificial con mis documentos?',
    answer:
        'Al subir un documento, la IA lo lee, incluso si está escrito a mano, identifica de qué tipo es (fórmula, examen, historia clínica, entre otros) y te sugiere la carpeta donde guardarlo. La decisión final siempre es tuya.\n\nLa IA es una herramienta de apoyo y puede cometer errores, por ejemplo con letra poco legible o documentos borrosos. Te recomendamos revisar la información antes de guardarla.',
  ),
  (
    question: '¿Dónde queda el documento original?',
    answer:
        'El original queda guardado en la carpeta que elegiste, dentro del perfil del animal. Puedes abrirlo o descargarlo cuando lo necesites.',
  ),
  (
    question: '¿Qué se comparte cuando envío el perfil de mi animal?',
    answer:
        'Se comparte la información básica del animal junto con los documentos originales. El resumen que genera Animal Record no se comparte: es una guía para que tú encuentres la información fácilmente.',
  ),
  (
    question: '¿La otra persona necesita tener la app?',
    answer:
        'No. Puedes compartir el perfil con un enlace o un código QR, y cualquier persona puede verlo sin descargar la app: un veterinario, un adoptante o un comprador.',
  ),
  (
    question: '¿Quién puede ver la información de mi animal?',
    answer:
        'Solo tú y las personas con las que decidas compartirla. En los ajustes de compartir eliges si se muestran tus datos de contacto. Puedes consultar la Política de privacidad en info.animalrecord.app.',
  ),
  (
    question: '¿Animal Record reemplaza un certificado oficial?',
    answer:
        'No. Animal Record organiza y conserva tus registros, pero los certificados oficiales los expiden los veterinarios o las entidades correspondientes.',
  ),
  (
    question: '¿Funciona sin internet?',
    answer:
        'Sí. Puedes registrar información sin conexión y la app la sincroniza automáticamente cuando vuelvas a tener señal.',
  ),
  (
    question: '¿Animal Record tiene costo?',
    answer: 'Puedes empezar a usarlo gratis.',
  ),
  supportArticle,
];
